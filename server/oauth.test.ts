import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { UnauthorizedError } from "@modelcontextprotocol/sdk/client/auth.js"
import type { OAuthClientProvider } from "@modelcontextprotocol/sdk/client/auth.js"
import type { OAuthClientInformationMixed, OAuthTokens } from "@modelcontextprotocol/sdk/shared/auth.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { app, call, newFoyer, rawDb } from "./fixtures.ts"

const CALLBACK = "https://claude.ai/api/mcp/auth_callback"
const requete = async (url: string | URL, init?: RequestInit) => app.request(String(url), init)

// ce qu'un client OAuth garde entre deux étapes, comme Claude.ai
const fournisseur = () => {
  const etat: { client?: OAuthClientInformationMixed; jetons?: OAuthTokens; verifier?: string; autorisation?: URL } = {}
  const p: OAuthClientProvider = {
    redirectUrl: CALLBACK,
    clientMetadata: { client_name: "Claude", redirect_uris: [CALLBACK], grant_types: ["authorization_code", "refresh_token"], response_types: ["code"], token_endpoint_auth_method: "none" },
    clientInformation: () => etat.client,
    saveClientInformation: (c) => void (etat.client = c),
    tokens: () => etat.jetons,
    saveTokens: (t) => void (etat.jetons = t),
    redirectToAuthorization: (url) => void (etat.autorisation = url),
    saveCodeVerifier: (v) => void (etat.verifier = v),
    codeVerifier: () => etat.verifier ?? "",
  }
  return { p, etat }
}
const transport = (p: OAuthClientProvider) => new StreamableHTTPClientTransport(new URL("http://test/mcp"), { authProvider: p, fetch: requete })

// la page d'autorisation, remplie comme par le membre : ses champs cachés, plus le code
const autoriser = async (url: URL, code: string) => {
  const page = await (await requete(url)).text()
  const champs = Object.fromEntries([...page.matchAll(/<input type="hidden" name="([^"]+)" value="([^"]*)">/g)].map((m) => [m[1], m[2].replace(/&#(\d+);/g, (_, n) => String.fromCharCode(+n))]))
  return requete("http://test/oauth/autoriser", { method: "POST", body: new URLSearchParams({ ...champs, code }) })
}

test("an assistant discovers the server, registers, is authorized with the app's code and calls the tools", async () => {
  const f = await newFoyer()
  const { p, etat } = fournisseur()
  const premier = transport(p)
  await assert.rejects(new Client({ name: "Claude", version: "1" }).connect(premier), UnauthorizedError)
  assert.ok(etat.client && etat.autorisation)
  assert.equal(etat.autorisation.pathname, "/oauth/autoriser")
  const page = await (await requete(etat.autorisation)).text()
  assert.match(page, /<strong>Claude<\/strong> demande à rédiger les recettes/)
  assert.match(page, /l'accès est envoyé à <strong>claude.ai<\/strong>/)
  assert.doesNotMatch(page, /Ce n'est pas l'adresse de Claude/)

  const { body: code } = await call("POST", "/moi/assistant", undefined, f.jeton)
  assert.match(code.code, /^[2-9A-HJKMNP-Z]{4}-[2-9A-HJKMNP-Z]{4}$/)
  const faux = await autoriser(etat.autorisation, "AAAA-AAAA")
  assert.equal(faux.status, 400)
  assert.match(await faux.text(), /Code inconnu ou expiré/)

  const retour = await autoriser(etat.autorisation, code.code.toLowerCase())
  assert.equal(retour.status, 302)
  const vers = new URL(retour.headers.get("location") ?? "")
  assert.equal(`${vers.origin}${vers.pathname}`, CALLBACK)
  assert.equal(vers.searchParams.get("state"), etat.autorisation.searchParams.get("state"))
  // le code de l'app ne sert qu'une fois
  assert.equal((await autoriser(etat.autorisation, code.code)).status, 400)

  await premier.finishAuth(vers.searchParams.get("code") ?? "")
  const client = new Client({ name: "Claude", version: "1" })
  await client.connect(transport(p))
  assert.ok((await client.listTools()).tools.some((t) => t.name === "brief_semaine"))
  assert.match(JSON.stringify(await client.callTool({ name: "brief_semaine", arguments: { semaine: "2026-W45" } })), /Alex/)
  await client.close()
})

test("tokens refresh once, a wrong verifier or redirect gets nothing, and the app disconnects its assistants", async () => {
  const f = await newFoyer()
  const { body: client } = await call("POST", "/oauth/clients", { client_name: "Claude", redirect_uris: [CALLBACK] })
  assert.equal((await call("POST", "/oauth/clients", { redirect_uris: ["http://pirate.example/cb"] })).status, 400)
  const verifier = "v".repeat(43)
  const challenge = Buffer.from(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier))).toString("base64url")
  const demande = (redirect: string) =>
    new URL(`http://test/oauth/autoriser?${new URLSearchParams({ response_type: "code", client_id: client.client_id, redirect_uri: redirect, code_challenge: challenge, code_challenge_method: "S256", state: "s" })}`)
  assert.equal((await requete(demande("https://pirate.example/cb"))).status, 400)
  // un client qui se dit Claude mais renvoie ailleurs : la page dit où part l'accès, et prévient
  const { body: faux } = await call("POST", "/oauth/clients", { client_name: "Claude", redirect_uris: ["https://pirate.example/cb"] })
  const piege = await (await requete(String(demande("https://pirate.example/cb")).replace(client.client_id, faux.client_id))).text()
  assert.match(piege, /l'accès est envoyé à <strong>pirate.example<\/strong>/)
  assert.match(piege, /Ce n'est pas l'adresse de Claude ni de ChatGPT/)
  const jeton = (corps: Record<string, string>) => requete("http://test/oauth/jeton", { method: "POST", body: new URLSearchParams({ client_id: client.client_id, ...corps }) })
  const obtenir = async (v: string) => {
    const code = (await call("POST", "/moi/assistant", undefined, f.jeton)).body.code
    const ret = new URL((await autoriser(demande(CALLBACK), code)).headers.get("location") ?? "")
    return jeton({ grant_type: "authorization_code", code: ret.searchParams.get("code") ?? "", code_verifier: v, redirect_uri: CALLBACK })
  }
  assert.equal((await (await obtenir("w".repeat(43))).json()).error, "invalid_grant")
  const reponse = await obtenir(verifier)
  assert.equal(reponse.headers.get("cache-control"), "no-store")
  const j = await reponse.json()
  assert.equal(j.token_type, "Bearer")
  const mcp = (acces: string) => requete("http://test/mcp", { method: "POST", headers: { authorization: `Bearer ${acces}`, "content-type": "application/json", accept: "application/json, text/event-stream" }, body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list" }) })
  assert.equal((await mcp(j.access_token)).status, 200)

  const r = await (await jeton({ grant_type: "refresh_token", refresh_token: j.refresh_token })).json()
  assert.ok(r.access_token)
  assert.equal((await (await jeton({ grant_type: "refresh_token", refresh_token: j.refresh_token })).json()).error, "invalid_grant")
  // un jeton d'assistant n'ouvre que le MCP
  assert.equal((await call("GET", "/recettes", undefined, r.access_token)).status, 401)

  // un client en Basic donne son identifiant dans l'en-tête ; un autre client ne brûle pas le jeton
  assert.equal((await (await jeton({ grant_type: "refresh_token", refresh_token: r.refresh_token, client_id: "autre" })).json()).error, "invalid_grant")
  const basic = await requete("http://test/oauth/jeton", {
    method: "POST",
    headers: { authorization: `Basic ${Buffer.from(`${client.client_id}:`).toString("base64")}` },
    body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: r.refresh_token }),
  })
  const b = await basic.json()
  assert.ok(b.access_token)
  assert.equal((await call("DELETE", "/moi/assistants", undefined, f.jeton)).status, 204)
  // révoqué puis oublié depuis longtemps, le client reste reconnu pour se reconnecter
  await rawDb.query("update oauth_clients set cree_le = now() - interval '2 days'")
  await call("POST", "/oauth/clients", { redirect_uris: [CALLBACK] })
  assert.equal((await requete(demande(CALLBACK))).status, 200)
  const mal = await requete("http://test/oauth/jeton", { method: "POST", headers: { authorization: `Basic ${Buffer.from("%E0%A4%A:x").toString("base64")}` }, body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: "x" }) })
  assert.equal(mal.status, 400)
  const refuse = await mcp(b.access_token)
  assert.equal(refuse.status, 401)
  assert.match(refuse.headers.get("www-authenticate") ?? "", /resource_metadata="http:\/\/test\/.well-known\/oauth-protected-resource"/)
  // derrière Traefik, les adresses annoncées sont en https
  const meta = await (await requete("http://batch.example/.well-known/oauth-authorization-server", { headers: { "x-forwarded-proto": "https" } })).json()
  assert.equal(meta.token_endpoint, "https://batch.example/oauth/jeton")
})

test("logging the phone out disconnects its assistants too", async () => {
  const f = await newFoyer()
  const { p, etat } = fournisseur()
  const t = transport(p)
  await assert.rejects(new Client({ name: "Claude", version: "1" }).connect(t), UnauthorizedError)
  const code = (await call("POST", "/moi/assistant", undefined, f.jeton)).body.code
  const retour = await autoriser(new URL(String(etat.autorisation)), code)
  await t.finishAuth(String(new URL(String(retour.headers.get("location"))).searchParams.get("code")))
  const outils = () =>
    requete("http://test/mcp", {
      method: "POST",
      headers: { authorization: `Bearer ${etat.jetons?.access_token}`, "content-type": "application/json", accept: "application/json, text/event-stream" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list" }),
    })
  assert.equal((await outils()).status, 200)
  assert.equal((await call("POST", "/moi/deconnexion", {}, f.jeton)).status, 204)
  assert.equal((await outils()).status, 401)
})

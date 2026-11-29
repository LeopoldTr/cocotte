import { createHash, randomBytes } from "node:crypto"
import type { Context, Hono } from "hono"
import { z } from "zod"
import type { Db } from "./db.ts"
import { hash, newJeton } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { pageAutoriser } from "./oauth-page.ts"

// L'assistant d'un membre (Claude, ChatGPT…) se connecte au MCP par OAuth 2.1 : enregistrement dynamique, PKCE, et à la place d'un mot de passe un code à usage unique affiché dans l'app.
const MINUTE = 60_000
const DUREE = { code_app: 10 * MINUTE, code: 5 * MINUTE, acces: 24 * 60 * MINUTE, rafraichir: 180 * 24 * 60 * MINUTE }
// sans 0/O ni 1/I/L : se recopie sans ambiguïté
const ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
const normerCode = (code: string) => code.toUpperCase().replace(/[^0-9A-Z]/g, "")

// derrière Traefik, l'URL publique vient des en-têtes transmis
const origine = (c: Context) => {
  const u = new URL(c.req.url)
  return `${c.req.header("x-forwarded-proto") ?? u.protocol.slice(0, -1)}://${c.req.header("x-forwarded-host") ?? u.host}`
}
export const metadonneesRessource = (c: Context) => `${origine(c)}/.well-known/oauth-protected-resource`

const redirection = z.url().refine((u) => {
  const { protocol, hostname } = new URL(u)
  return protocol === "https:" || (protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(hostname))
}, "https, ou http sur la machine locale")
const Client = z.object({ redirect_uris: z.array(redirection).min(1).max(10), client_name: z.string().trim().max(100).optional() })
const Demande = z.object({
  response_type: z.literal("code"),
  client_id: z.string().max(100),
  redirect_uri: z.string().max(2000),
  code_challenge: z.string().regex(/^[A-Za-z0-9_-]{43,128}$/),
  code_challenge_method: z.literal("S256"),
  state: z.string().max(2000).optional(),
})

// un client qui s'authentifie en Basic donne son client_id dans l'en-tête plutôt que dans le corps
const clientBasic = (authorization = "") => {
  try {
    return /^Basic /.test(authorization) ? decodeURIComponent(Buffer.from(authorization.slice(6), "base64").toString().split(":")[0]) : undefined
  } catch {
    return undefined
  }
}
const s256 = (verifier: string) => createHash("sha256").update(verifier).digest("base64url")
const erreur = (c: Context, error: string, error_description: string, status: 400 | 401 = 400) => c.json({ error, error_description }, status)

// Plus aucun assistant pour ce membre : jetons, codes d'autorisation en cours et codes de l'app encore valides
export async function deconnecterAssistants(db: Db, membre: string) {
  for (const table of ["jetons_assistant", "oauth_codes", "codes_assistant"]) await db.query(`delete from ${table} where membre_id = $1`, [membre])
}

// Le membre derrière un jeton d'accès d'assistant encore valide
export async function membreAssistant(db: Db, jeton: string) {
  const [m] = await db.query<Membre>(
    "select m.id, m.foyer_id, m.nom, m.preferences, m.profil from jetons_assistant j join membres m on m.id = j.membre_id where j.hash = $1 and j.type = 'acces' and j.expire > now()",
    [hash(jeton)],
  )
  return m
}

export function routesOAuth(app: Hono<Env>, db: Db) {
  const ressource = (c: Context) => ({ resource: `${origine(c)}/mcp`, authorization_servers: [origine(c)], bearer_methods_supported: ["header"], resource_name: "Cocotte" })
  app.get("/.well-known/oauth-protected-resource", (c) => c.json(ressource(c)))
  app.get("/.well-known/oauth-protected-resource/mcp", (c) => c.json(ressource(c)))
  app.get("/.well-known/oauth-authorization-server", (c) => {
    const o = origine(c)
    return c.json({
      issuer: o,
      authorization_endpoint: `${o}/oauth/autoriser`,
      token_endpoint: `${o}/oauth/jeton`,
      registration_endpoint: `${o}/oauth/clients`,
      response_types_supported: ["code"],
      grant_types_supported: ["authorization_code", "refresh_token"],
      code_challenge_methods_supported: ["S256"],
      token_endpoint_auth_methods_supported: ["none"],
    })
  })

  app.post("/oauth/clients", async (c) => {
    const corps = Client.safeParse(await c.req.json().catch(() => undefined))
    if (!corps.success) return erreur(c, "invalid_client_metadata", corps.error.issues.map((i) => `${i.path.join(".")} : ${i.message}`).join(" ; "))
    // l'enregistrement est ouvert : les clients jamais autorisés ne restent qu'un jour
    await db.query("delete from oauth_clients where autorise_le is null and cree_le < now() - interval '1 day'")
    const id = randomBytes(16).toString("base64url")
    const nom = corps.data.client_name ?? "assistant"
    await db.query("insert into oauth_clients (id, nom, redirect_uris) values ($1, $2, $3::text::jsonb)", [id, nom, JSON.stringify(corps.data.redirect_uris)])
    return c.json(
      { client_id: id, client_name: nom, redirect_uris: corps.data.redirect_uris, token_endpoint_auth_method: "none", grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] },
      201,
    )
  })

  // une demande mal formée ou une redirection inconnue s'affiche ici : on ne redirige jamais vers une adresse non enregistrée
  type Verdict = { ok: false; refus: string } | { ok: true; d: z.infer<typeof Demande>; client: string }
  const demande = async (params: Record<string, unknown>): Promise<Verdict> => {
    const d = Demande.safeParse(params)
    if (!d.success) return { ok: false, refus: "Demande de connexion incomplète : relance la connexion depuis ton assistant." }
    const [client] = await db.query<{ nom: string; redirect_uris: string[] }>("select nom, redirect_uris from oauth_clients where id = $1", [d.data.client_id])
    if (!client || !client.redirect_uris.includes(d.data.redirect_uri)) return { ok: false, refus: "Assistant inconnu : relance la connexion depuis ton assistant." }
    return { ok: true, d: d.data, client: client.nom }
  }

  app.get("/oauth/autoriser", async (c) => {
    const r = await demande(c.req.query())
    return !r.ok ? c.html(pageAutoriser({ refus: r.refus }), 400) : c.html(pageAutoriser({ client: r.client, champs: r.d, vers: new URL(r.d.redirect_uri).host }))
  })

  // le code d'autorisation, lié au membre du code de l'app, renvoyé à l'adresse enregistrée de l'assistant
  const autorisation = async (d: z.infer<typeof Demande>, membre: string) => {
    const code = newJeton()
    await db.query("insert into oauth_codes (code_hash, client_id, membre_id, redirect_uri, challenge, expire) values ($1, $2, $3, $4, $5, $6)", [
      hash(code),
      d.client_id,
      membre,
      d.redirect_uri,
      d.code_challenge,
      new Date(Date.now() + DUREE.code),
    ])
    const retour = new URL(d.redirect_uri)
    for (const [k, v] of Object.entries({ code, state: d.state })) if (v) retour.searchParams.set(k, v)
    return retour.toString()
  }

  app.post("/oauth/autoriser", async (c) => {
    const form = Object.fromEntries(Object.entries(await c.req.parseBody()).map(([k, v]) => [k, String(v)]))
    const r = await demande(form)
    if (!r.ok) return c.html(pageAutoriser({ refus: r.refus }), 400)
    const [code] = await db.query<{ membre_id: string }>("delete from codes_assistant where code_hash = $1 and expire > now() returning membre_id", [hash(normerCode(String(form.code)))])
    if (!code) return c.html(pageAutoriser({ client: r.client, champs: r.d, vers: new URL(r.d.redirect_uri).host, erreur: "Code inconnu ou expiré : demandes-en un nouveau dans l'app." }), 400)
    return c.redirect(await autorisation(r.d, code.membre_id), 302)
  })

  const emettre = async (client: string, membre: string) => {
    for (const table of ["jetons_assistant", "oauth_codes", "codes_assistant"]) await db.query(`delete from ${table} where expire < now()`)
    await db.query("update oauth_clients set autorise_le = now() where id = $1 and autorise_le is null", [client])
    const [acces, rafraichir] = [newJeton(), newJeton()]
    for (const [jeton, type] of [[acces, "acces"], [rafraichir, "rafraichir"]] as const)
      await db.query("insert into jetons_assistant (hash, type, client_id, membre_id, expire) values ($1, $2, $3, $4, $5)", [hash(jeton), type, client, membre, new Date(Date.now() + DUREE[type])])
    return { access_token: acces, token_type: "Bearer", expires_in: DUREE.acces / 1000, refresh_token: rafraichir }
  }

  // Les deux façons d'obtenir des jetons ; null : refusé. Le code comme le jeton de rafraîchissement ne servent qu'une fois.
  type Champs = Record<string, string | undefined>
  const echanges: Record<string, (f: Champs) => Promise<{ client_id: string; membre_id: string } | null>> = {
    authorization_code: async (f) => {
      const [code] = await db.query<{ client_id: string; membre_id: string; redirect_uri: string; challenge: string }>(
        "delete from oauth_codes where code_hash = $1 and client_id = $2 and expire > now() returning client_id, membre_id, redirect_uri, challenge",
        [hash(String(f.code)), String(f.client_id)],
      )
      const attendu = code && [code.client_id, code.redirect_uri, code.challenge].join("\n")
      return attendu === [f.client_id, f.redirect_uri, s256(String(f.code_verifier))].join("\n") ? code : null
    },
    refresh_token: async (f) => {
      const [j] = await db.query<{ client_id: string; membre_id: string }>(
        "delete from jetons_assistant where hash = $1 and type = 'rafraichir' and client_id = $2 and expire > now() returning client_id, membre_id",
        [hash(String(f.refresh_token)), String(f.client_id)],
      )
      return j ?? null
    },
  }

  app.post("/oauth/jeton", async (c) => {
    const f: Champs = { client_id: clientBasic(c.req.header("authorization")), ...Object.fromEntries(Object.entries(await c.req.parseBody()).map(([k, v]) => [k, String(v)])) }
    c.header("cache-control", "no-store")
    const echange = Object.hasOwn(echanges, String(f.grant_type)) ? echanges[String(f.grant_type)] : undefined
    if (!echange) return erreur(c, "unsupported_grant_type", "authorization_code ou refresh_token")
    const ok = await echange(f)
    return ok ? c.json(await emettre(ok.client_id, ok.membre_id)) : erreur(c, "invalid_grant", "code ou jeton invalide ou expiré")
  })
}

// Côté app, derrière le jeton du téléphone : le code à recopier dans l'assistant, et la déconnexion de tous ses assistants
export function routesAssistants(app: Hono<Env>, db: Db) {
  app.post("/moi/assistant", async (c) => {
    const code = Array.from(randomBytes(8), (b) => ALPHABET[b % ALPHABET.length]).join("")
    const expire = new Date(Date.now() + DUREE.code_app)
    await db.query("insert into codes_assistant (code_hash, membre_id, expire) values ($1, $2, $3)", [hash(code), c.get("membre").id, expire])
    return c.json({ code: `${code.slice(0, 4)}-${code.slice(4)}`, expire: expire.toISOString() }, 201)
  })
  app.delete("/moi/assistants", async (c) => {
    await deconnecterAssistants(db, c.get("membre").id)
    return c.body(null, 204)
  })
}

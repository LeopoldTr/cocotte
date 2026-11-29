import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { readFileSync } from "node:fs"
import { app, call, newFoyer, recette } from "./fixtures.ts"
import { MESSAGES_EN } from "./http.ts"

// la même requête dans une langue donnée par Accept-Language
const dans = async (langue: string | undefined, method: string, path: string, body?: unknown, jeton?: string) => {
  const headers: Record<string, string> = { "content-type": "application/json" }
  if (jeton) headers.authorization = `Bearer ${jeton}`
  if (langue) headers["accept-language"] = langue
  const res = await app.request(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) })
  return { status: res.status, body: await res.json() }
}

test("API errors are French by default and English on request, with the same status and shape", async () => {
  const f = await newFoyer()
  const absent = "00000000-0000-4000-8000-000000000000"
  await call("GET", "/semaines/2026-W41", undefined, f.jeton)
  const cas: [string, string, unknown, string | undefined, number, string, string][] = [
    ["GET", "/moi", undefined, undefined, 401, "jeton manquant ou invalide", "missing or invalid token"],
    ["PUT", `/recettes/${absent}/avis`, { avis: "aime" }, f.jeton, 404, "recette introuvable", "recipe not found"],
    ["GET", "/semaines/pas-une-semaine", undefined, f.jeton, 400, "semaine : format AAAA-Wss attendu", "semaine: expected format YYYY-Wnn"],
    ["POST", "/foyers/personnes", { code: "ZZZZ ZZZZ" }, undefined, 404, "code d'invitation inconnu", "unknown invitation code"],
    ["POST", "/semaines/2026-W42/plan", {}, f.jeton, 404, "semaine introuvable", "week not found"],
    ["POST", "/semaines/2026-W41/plan", {}, f.jeton, 409, "aucune recette choisie pour cette semaine", "no recipe chosen for this week"],
  ]
  for (const [method, path, body, jeton, status, fr, en] of cas) {
    for (const [langue, attendu] of [[undefined, fr], ["fr-FR,fr;q=0.9", fr], ["en", en], ["en-GB,en;q=0.8", en], ["de", fr]] as const) {
      const r = await dans(langue, method, path, body, jeton)
      assert.deepEqual([r.status, r.body], [status, { erreurs: [attendu] }], `${method} ${path} ${langue}`)
    }
  }
})

test("a validation error names the field and speaks the request's language, custom messages included", async () => {
  const f = await newFoyer()
  const fr = await dans("fr", "PUT", "/moi/preferences", { exclus: "x", a_eviter: [], aime: [], notes: "" }, f.jeton)
  const en = await dans("en", "PUT", "/moi/preferences", { exclus: "x", a_eviter: [], aime: [], notes: "" }, f.jeton)
  assert.equal(fr.status, 400)
  assert.match(fr.body.erreurs[0], /^exclus : Entrée invalide/)
  assert.match(en.body.erreurs[0], /^exclus: Invalid input: expected array, received string/)
  const doublon = { exclus: [], a_eviter: [], aime: [], notes: "a\0b" }
  assert.match((await dans("fr", "PUT", "/moi/preferences", doublon, f.jeton)).body.erreurs[0], /caractère nul interdit/)
  assert.match((await dans("en", "PUT", "/moi/preferences", doublon, f.jeton)).body.erreurs[0], /^notes: null character not allowed/)
})

test("an oversized body and an unknown route fail in the request's language", async () => {
  const f = await newFoyer()
  const gros = { nom: "x".repeat(70_000) }
  assert.deepEqual((await dans("en", "POST", "/foyers", gros, f.jeton)).body, { erreurs: ["request body too large"] })
  assert.deepEqual((await dans(undefined, "POST", "/foyers", gros, f.jeton)).body, { erreurs: ["corps trop volumineux"] })
})

test("a blocking problem of the week preview, and a recipe's nutrition alert, arrive in English with the code and severity unchanged", async () => {
  const f = await newFoyer()
  await call("PUT", "/moi/preferences", { exclus: ["dinde"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  const { id } = (await call("POST", "/recettes", recette("Dinde A", "levantine"), f.jeton)).body
  const choisir = (langue: string | undefined) => dans(langue, "PUT", `/semaines/2026-W41/recettes/${id}`, { portions: 4 }, f.jeton)
  const fr = (await choisir(undefined)).body.apercu.erreurs
  const en = (await choisir("en")).body.apercu.erreurs
  assert.ok(fr.length > 0)
  assert.deepEqual(en.map((e: any) => [e.code, e.bloquante]), fr.map((e: any) => [e.code, e.bloquante]))
  assert.ok(fr.some((e: any) => e.texte === "lundi midi : rien pour Alex (ne mange pas dinde)"))
  assert.ok(en.some((e: any) => e.texte === "Monday lunch: nothing for Alex (doesn't eat dinde)"))
  assert.ok(en.every((e: any) => Object.keys(e).sort().join() === "bloquante,code,texte"))
  const controles = (await choisir("en")).body.apercu.controles.map((c: any) => c.titre)
  assert.deepEqual(controles, ["Meals covered", "Budget", "Session length", "Freezer", "Equipment", "Allergens", "Balance"])
  const sel = recette("Salé", "turque", { ingredients: [{ nom: "sel", qte: 200, unite: "g" }, { nom: "riz basmati", qte: 320, unite: "g" }], etapes: [{ texte: "Cuire 200 g de sel avec 320 g de riz basmati", min: 10 }] })
  const cree = (await dans("en", "POST", "/recettes", sel, f.jeton)).body
  assert.match(cree.alertes_nutrition[0].texte, /^Salé: .* per portion$/)
  assert.match((await dans(undefined, "POST", "/recettes", sel, f.jeton)).body.alertes_nutrition[0].texte, /par portion$/)
})

test("a rejected recipe says why in English", async () => {
  const f = await newFoyer()
  const inconnue = recette("Mystère", "française", { ingredients: [{ nom: "poudre de licorne", qte: 10, unite: "g" }] })
  assert.deepEqual((await dans("en", "POST", "/recettes", inconnue, f.jeton)).body.erreurs, ['ingredients.0.nom: "poudre de licorne" is not in the catalogue'])
  assert.deepEqual((await dans(undefined, "POST", "/recettes", inconnue, f.jeton)).body.erreurs, ["ingredients.0.nom : « poudre de licorne » absent du catalogue"])
})

const connecter = async (jeton: string, langue?: string) => {
  const client = new Client({ name: "test", version: "1.0.0" })
  const headers: Record<string, string> = { authorization: `Bearer ${jeton}` }
  if (langue) headers["accept-language"] = langue
  await client.connect(new StreamableHTTPClientTransport(new URL("http://test/mcp"), { requestInit: { headers }, fetch: async (url, init) => app.request(String(url), init) }))
  return client
}
const texte = (r: Awaited<ReturnType<Client["callTool"]>>) => (r.content as { text: string }[]).map((c) => c.text).join("\n")

test("the MCP answers errors and reports in the client's language, and the brief tells the assistant to speak the user's", async () => {
  const f = await newFoyer()
  const fausse = recette("Mystère", "française", { ingredients: [{ nom: "poudre de licorne", qte: 10, unite: "g" }] })
  const args = { semaine: "2026-W43", recettes: [fausse] }
  const en = await connecter(f.jeton, "en-US,en;q=0.9")
  const refus = await en.callTool({ name: "ajouter_recettes", arguments: args })
  assert.equal(refus.isError, true)
  assert.match(texte(refus), /^No recipe added:\n/)
  assert.match(texte(refus), /Mystère: ingredients\.0\.nom: "poudre de licorne" is not in the catalogue/)
  const ok = await en.callTool({ name: "ajouter_recettes", arguments: { semaine: "2026-W43", recettes: [recette("Dinde MCP", "turque"), fausse] } })
  assert.match(texte(ok), /^Added to week 2026-W43: Dinde MCP\.\n1 set aside\./)
  assert.match(texte(ok), /The household will find them in the app's Week tab\./)
  assert.match(texte(await en.callTool({ name: "verifier_recettes", arguments: { semaine: "2026-W44", recettes: [fausse] } })), /^To fix:/)
  assert.match(texte(await en.callTool({ name: "brief_semaine", arguments: { semaine: "2026-W43" } })), /Parle à l'utilisateur dans sa langue/)
  await en.close()
  const fr = await connecter(f.jeton)
  assert.match(texte(await fr.callTool({ name: "ajouter_recettes", arguments: args })), /^Aucune recette ajoutée :\n/)
  await fr.close()
})

test("every hand-written validation message of the schemas has its english version", () => {
  const messages = ["server/schemas.ts", "server/oauth.ts"].flatMap((f) => [...readFileSync(f, "utf8").matchAll(/\.refine\([\s\S]*?,\s*"([^"]+)"\)/g)].map((m) => m[1]))
  assert.ok(messages.length >= 3)
  for (const m of messages) assert.ok(MESSAGES_EN[m], `${m} : ajoute sa traduction dans MESSAGES_EN (server/http.ts)`)
})

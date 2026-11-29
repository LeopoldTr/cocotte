import { before, test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { createApp, loadData } from "../../server/app.ts"
import { migrate, type Db } from "../../server/db.ts"
import { semerCatalogue } from "./catalogue-factice.ts"
import { IDEES } from "./recettes-factices.ts"
import { foyerType, semaineValidee } from "./foyer-type.ts"

// le chemin gratuit du skill verifier-app : si les contrôles du serveur changent, ce test casse avant les flows Maestro
let appel: Parameters<typeof foyerType>[0]
before(async () => {
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db)
  await semerCatalogue(db, loadData(new URL("../../", import.meta.url)))
  const app = createApp({ now: () => new Date("2026-09-01T08:00:00Z"), db, data: loadData(new URL("../../", import.meta.url)) })
  appel = async (method, path, body, jeton) => {
    const headers: Record<string, string> = { "content-type": "application/json", accept: "application/json, text/event-stream", ...(jeton && { authorization: `Bearer ${jeton}` }) }
    const res = await app.request(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) })
    return { status: res.status, body: await res.json() }
  }
})

test("the fake recipes added through the MCP arrive chosen for the Maestro household, and the session is their recipes' steps", async () => {
  const { jeton } = await foyerType(appel)
  const week = await semaineValidee(appel, "2026-W40", jeton)
  assert.ok(week.propositions.filter((p: any) => p.portions > 0).length >= 2)
  assert.deepEqual(week.apercu?.erreurs ?? [], [])
  assert.ok(week.menu.session.length > 4)
  assert.ok(week.menu.session.every((st: any) => st.pour.length === 1 && st.titre === undefined))
})

test("every fake recipe is accepted by the MCP's checks: none is dropped", async () => {
  const { jeton } = await foyerType(appel)
  const ajout = await appel("POST", "/mcp", { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "ajouter_recettes", arguments: { semaine: "2026-W50", recettes: IDEES } } }, jeton)
  assert.doesNotMatch(ajout.body.result?.content[0].text ?? "", /écartée/)
  assert.equal((await appel("GET", "/semaines/2026-W50", undefined, jeton)).body.propositions?.length, IDEES.length)
})

test("the seeded catalogue is fully verified and proposes a week to the Maestro household without any LLM", async () => {
  const { jeton } = await foyerType(appel)
  assert.equal(((await appel("GET", "/decouvrir?n=30", undefined, jeton)).body as unknown[]).length, 14)
  const r = await appel("POST", "/semaines/2026-W41/proposer", {}, jeton)
  assert.equal(r.status, 200)
  assert.deepEqual(r.body.apercu?.erreurs, [])
  // la recette aux arachides, ajoutée par ma-semaine.yaml, bloque la validation pour Lina
  const recettes = (await appel("GET", "/recettes", undefined, jeton)).body as { id: string; nom: string }[]
  const arachides = recettes.find((x) => x.nom === "Nouilles sautées aux cacahuètes")!
  const avec = (await appel("PUT", `/semaines/2026-W41/recettes/${arachides.id}`, { portions: 2 }, jeton)).body
  assert.deepEqual(
    avec.apercu?.erreurs.filter((e) => e.code === "allergene"),
    [{ code: "allergene", bloquante: true, texte: "arachides : cacahuète (Nouilles sautées aux cacahuètes) — Lina" }],
  )
})

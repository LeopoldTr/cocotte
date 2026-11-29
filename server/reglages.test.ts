import { copyFileSync, mkdtempSync, readdirSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { migrate, type Db } from "./db.ts"
import { call, newFoyer, recette } from "./fixtures.ts"

const TOUS = Array(14).fill("maison")

test("the guided settings are validated: weekdays 1 to 7 without duplicates, at most 6 days off, known equipment and shopping places", async () => {
  const f = await newFoyer()
  const regler = (r: object) => call("PUT", "/foyer/reglages", r, f.jeton)
  const ok = await regler({ jours_off: [7], jour_courses: 6, lieu_courses: "marche", equipement: ["four", "airfryer"] })
  assert.equal(ok.status, 200)
  assert.deepEqual([ok.body.reglages.jours_off, ok.body.reglages.jour_courses, ok.body.reglages.lieu_courses, ok.body.reglages.equipement], [[7], 6, "marche", ["four", "airfryer"]])
  for (const r of [{ jours_off: [8] }, { jours_off: [1, 1] }, { jours_off: [1, 2, 3, 4, 5, 6, 7] }, { jour_courses: 0 }, { lieu_courses: "epicerie" }, { equipement: ["four", "four"] }, { equipement: ["Thermomix"] }])
    assert.equal((await regler(r)).status, 400, JSON.stringify(r))
  assert.equal((await regler({ jour_courses: null, lieu_courses: null })).status, 200)
})

test("a day off serves nobody that weekday, members added later included, and changing it flags the plan", async () => {
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: TOUS } }, f.jeton)
  // session le dimanche : le plan va du lundi (jour 1) au dimanche (jour 7)
  await call("PUT", "/foyer/reglages", { jours_off: [7] }, f.jeton)
  await call("POST", "/membres", { nom: "Sam", profil: { repas: TOUS } }, f.jeton)
  assert.equal((await call("GET", "/moi", undefined, f.jeton)).body.foyer.objectif, 24)
  const r = (await call("POST", "/recettes", recette("Dinde", "levantine", { portions: 24 }), f.jeton)).body
  const week = (await call("PUT", `/semaines/2026-W39/recettes/${r.id}`, { portions: 24 }, f.jeton)).body
  assert.equal(week.apercu.couverts.total, 12)
  const plan = (await call("POST", "/semaines/2026-W39/plan", {}, f.jeton)).body
  const servis = plan.rapport.planning.flatMap((j: any) => j.repas.map(() => j.jour))
  assert.ok(servis.length > 0 && !servis.includes(7), JSON.stringify(servis))
  // la grille de chacun reste telle quelle
  assert.deepEqual((await call("GET", "/moi", undefined, f.jeton)).body.membre.profil.repas, TOUS)
  assert.equal((await call("GET", "/semaines/2026-W39", undefined, f.jeton)).body.foyer_change, false)
  await call("PUT", "/foyer/reglages", { jours_off: [6, 7] }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W39", undefined, f.jeton)).body.foyer_change, true)
})

test("migrating turns the free-text equipment into typed values and fills in the new settings", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "017")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const avant = { budget_max: 100, session_max_min: 240, anti_repetition_semaines: 4, cuisines: ["turque"], contenants: "", lieu: "", style: "", cuisiniers: 2, jour_session: 7, congelateur: null, pret: true }
  const foyer = (nom: string, materiel: string[]) => db.query("insert into foyers (nom, code, reglages) values ($1, $1, $2::text::jsonb)", [nom, JSON.stringify({ ...avant, materiel })])
  await foyer("Prod", ["four", "air fryer", "Thermomix", "micro-ondes"])
  await foyer("Autres", ["Cookeo", "cocotte-minute", "Slow cooker", "Mixeur plongeant", "blender", "Four à chaleur tournante", "grille-pain", "Plancha"])
  await foyer("Vide", [])
  await migrate(db)
  const reglages = Object.fromEntries((await db.query("select nom, reglages from foyers")).map((r) => [r.nom, r.reglages]))
  assert.deepEqual(reglages["Prod"], { ...avant, equipement: ["four", "airfryer", "robot_cuiseur", "micro_ondes"], jours_off: [], jour_courses: null, lieu_courses: null, pays: null })
  assert.deepEqual(reglages["Autres"].equipement, ["autocuiseur", "mijoteuse", "mixeur", "blender", "four", "plancha"])
  assert.deepEqual(reglages["Vide"].equipement, [])
})

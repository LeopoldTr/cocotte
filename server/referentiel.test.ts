import { readFileSync } from "node:fs"
import { test } from "node:test"
import assert from "node:assert/strict"
import { referentiel } from "../bc/referentiel.ts"
import { RAYONS } from "../bc/types.ts"
import { loadData } from "./app.ts"
import { app, call, rawDb } from "./fixtures.ts"
import { Personne, Reglages } from "./schemas.ts"

const cles = (l: { cle: string }[]) => l.map((x) => x.cle)

test("the reference is public and lists every vocabulary of the app", async () => {
  const r = await call("GET", "/reference")
  assert.equal(r.status, 200)
  const ref = r.body
  assert.deepEqual(Object.keys(ref), ["equipements", "regimes", "allergenes", "pays", "lieux_courses", "rayons", "rayons_noms"])
  assert.deepEqual(ref.equipements.find((e: { cle: string }) => e.cle === "robot_cuiseur"), { cle: "robot_cuiseur", libelle: "Robot cuiseur", exemples: "Thermomix, Monsieur Cuisine…" })
  assert.equal(ref.allergenes.length, 14)
  assert.equal(ref.rayons[0], "Fruits et légumes")
})

test("an English app reads the reference in English, with the same keys", async () => {
  const r = await app.request("/reference", { headers: { "accept-language": "en-GB" } })
  const en = (await r.json()) as ReturnType<typeof referentiel>
  const fr = referentiel()
  for (const k of ["equipements", "regimes", "allergenes", "pays", "lieux_courses", "rayons_noms"] as const) assert.deepEqual(cles(en[k]), cles(fr[k]))
  assert.deepEqual(en.rayons, fr.rayons)
  const nom = Object.fromEntries(en.allergenes.map((a) => [a.cle, a.libelle]))
  assert.deepEqual([nom.arachides, nom.crustaces, nom.fruits_a_coque], ["peanuts", "crustaceans", "tree nuts"])
  assert.deepEqual(en.rayons_noms[0], { cle: "Fruits et légumes", libelle: "Fruit and vegetables" })
  assert.equal(en.regimes[1].aide, "Pescatarian: fish, no meat")
  assert.equal(en.pays.find((p) => p.cle === "DE")?.nom, "Germany")
})

test("the validation accepts exactly the keys of the reference", () => {
  const ref = referentiel()
  const profil = Personne.shape.profil.unwrap().shape
  assert.deepEqual(Reglages.shape.equipement.element.options, cles(ref.equipements))
  assert.deepEqual(Reglages.shape.lieu_courses.unwrap().options, cles(ref.lieux_courses))
  assert.deepEqual(Reglages.shape.pays.unwrap().options, cles(ref.pays))
  assert.deepEqual(profil.regime.unwrap().options, cles(ref.regimes))
  assert.deepEqual(profil.allergenes.unwrap().element.options, cles(ref.allergenes))
})

test("every shelf of the catalog has its place in the shopping order", () => {
  const rayons = new Set(Object.values(loadData(new URL("..", import.meta.url)).catalog).map((it) => it.rayon))
  assert.deepEqual([...rayons].filter((r) => !(RAYONS as readonly string[]).includes(r)), [])
})

test("the reference served by the fake server of the app tests is the real one", () => {
  const fixture = JSON.parse(readFileSync(new URL("../app/test/fixtures/referentiel.json", import.meta.url), "utf8"))
  assert.deepEqual(fixture, referentiel(), "régénère-la : node -e 'import(\"./bc/referentiel.ts\").then(m=>console.log(JSON.stringify(m.referentiel(),null,2)))' > app/test/fixtures/referentiel.json")
})

test("a shelf learned outside the list moves to the grocery shelf", async () => {
  await rawDb.query(`insert into ingredients (nom, item) values ('égaré', '{"rayon":"Jardinerie"}'), ('rangé', '{"rayon":"Frais"}')`)
  await rawDb.exec(readFileSync(new URL("migrations/023_ingredients_rayon.sql", import.meta.url), "utf8"))
  const rows = await rawDb.query<{ nom: string; rayon: string }>("select nom, item->>'rayon' as rayon from ingredients where nom in ('égaré', 'rangé')")
  assert.deepEqual(Object.fromEntries(rows.map((r) => [r.nom, r.rayon])), { égaré: "Épicerie", rangé: "Frais" })
})

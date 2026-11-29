import { readFileSync } from "node:fs"
import { test } from "node:test"
import assert from "node:assert/strict"
import { referentiel } from "../bc/referentiel.ts"
import { RAYONS } from "../bc/types.ts"
import { loadData } from "./app.ts"
import { call, rawDb } from "./fixtures.ts"
import { Personne, Reglages } from "./schemas.ts"

const cles = (l: { cle: string }[]) => l.map((x) => x.cle)

test("the reference is public and lists every vocabulary of the app", async () => {
  const r = await call("GET", "/reference")
  assert.equal(r.status, 200)
  const ref = r.body
  assert.deepEqual(Object.keys(ref), ["equipements", "regimes", "allergenes", "pays", "lieux_courses", "rayons"])
  assert.deepEqual(ref.equipements.find((e: { cle: string }) => e.cle === "robot_cuiseur"), { cle: "robot_cuiseur", libelle: "Robot cuiseur", exemples: "Thermomix, Monsieur Cuisine…" })
  assert.equal(ref.allergenes.length, 14)
  assert.equal(ref.rayons[0], "Fruits et légumes")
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

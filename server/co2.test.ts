import { test } from "node:test"
import assert from "node:assert/strict"
import { call, newFoyer, recette } from "./fixtures.ts"

const ingredients = (...l: [string, number][]) => l.map(([nom, qte]) => ({ nom, qte, unite: "g" }))

test("a recipe shows its carbon footprint per portion, ranked against the ADEME reference meals", async () => {
  const f = await newFoyer()
  const creer = async (nom: string, l: [string, number][]) => (await call("POST", "/recettes", recette(nom, "française", { ingredients: ingredients(...l) }), f.jeton)).body
  const boeuf = await creer("Bourguignon", [["bœuf à bourguignon", 800], ["carotte", 400]])
  const lentilles = await creer("Dal", [["lentilles corail", 300], ["carotte", 400]])
  assert.deepEqual([boeuf.co2_niveau, lentilles.co2_niveau, boeuf.sans_co2], ["eleve", "faible", []])
  assert.ok(boeuf.co2_portion > 4 && lentilles.co2_portion < 0.5)
})

test("out-of-season produce follows the household's country: shifted south of the equator, none in the tropics", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Velouté", "française", { ingredients: ingredients(["asperge verte", 300], ["potimarron", 600], ["riz basmati", 200]) }), f.jeton)).body
  const hors = async () => (await call("GET", "/recettes", undefined, f.jeton)).body.find((x: { id: string }) => x.id === r.id).hors_saison
  // septembre : l'asperge est finie, le potimarron commence
  assert.deepEqual(r.hors_saison, ["asperge verte"])
  await call("PUT", "/foyer/reglages", { pays: "AU" }, f.jeton)
  assert.deepEqual(await hors(), ["asperge verte", "potimarron"])
  await call("PUT", "/foyer/reglages", { pays: "RE" }, f.jeton)
  assert.deepEqual(await hors(), [])
})

test("the week preview adds up the footprint of the chosen portions and lists what is out of season that month", async () => {
  const f = await newFoyer()
  const creer = async (nom: string, l: [string, number][]) => (await call("POST", "/recettes", recette(nom, "française", { ingredients: ingredients(...l) }), f.jeton)).body.id
  const boeuf = await creer("Bourguignon", [["bœuf à bourguignon", 800], ["asperge verte", 400]])
  const dal = await creer("Dal", [["lentilles corail", 300], ["carotte", 400]])
  await call("GET", "/semaines/2026-W41", undefined, f.jeton)
  await call("PUT", `/semaines/2026-W41/recettes/${dal}`, { portions: 4 }, f.jeton)
  const seul = (await call("GET", "/semaines/2026-W41", undefined, f.jeton)).body.apercu
  const w = (await call("PUT", `/semaines/2026-W41/recettes/${boeuf}`, { portions: 4 }, f.jeton)).body.apercu
  assert.deepEqual([seul.co2_niveau, seul.hors_saison, w.hors_saison], ["faible", [], ["asperge verte"]])
  assert.ok(w.co2_portion > seul.co2_portion)
})

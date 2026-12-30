import { test } from "node:test"
import assert from "node:assert/strict"
import { etiqueter, pucesDuMois, VERSION, vocabulaire } from "./envies.ts"
import { app, auCatalogue, call, newFoyer, rawDb, recette } from "./fixtures.ts"

const creer = async (jeton: string, nom: string) => (await call("POST", "/recettes", recette(nom, "française"), jeton)).body.id as string
const rangs = async (jeton: string) => (await call("GET", "/envies", undefined, jeton)).body

test("the vocabulary is served with the ranks of the household's recipes", async () => {
  const f = await newFoyer("Famille Envies", "Alex")
  const salade = await creer(f.jeton, "Salade de riz")
  const mijote = await creer(f.jeton, "Dinde mijotée")
  assert.deepEqual((await rangs(f.jeton)).recettes, {}, "sans envies données, une recette n'est pas classée")
  await etiqueter(rawDb, salade, ["frais_leger"])
  await etiqueter(rawDb, mijote, ["reconfortant"])
  const lus = await rangs(f.jeton)
  assert.ok(lus.vocabulaire.length >= 8)
  assert.deepEqual(lus.vocabulaire, vocabulaire)
  assert.deepEqual([lus.recettes[salade].frais_leger, lus.recettes[mijote].frais_leger], [1, 0])
  assert.deepEqual([lus.recettes[salade].reconfortant, lus.recettes[mijote].reconfortant], [0, 1])
  assert.deepEqual([lus.recettes[salade].festif, lus.recettes[mijote].festif], [0.5, 0.5])
  const autre = await newFoyer("Voisins", "Camille")
  assert.deepEqual((await rangs(autre.jeton)).recettes, {})
})

test("tagging again replaces the envies, and envies of an older vocabulary no longer count", async () => {
  const f = await newFoyer("Famille Retag", "Alex")
  const a = await creer(f.jeton, "Blanquette")
  const b = await creer(f.jeton, "Taboulé")
  await etiqueter(rawDb, a, ["reconfortant"])
  await etiqueter(rawDb, b, ["frais_leger"])
  await etiqueter(rawDb, a, ["frais_leger"])
  const lus = (await rangs(f.jeton)).recettes
  assert.equal(lus[a].reconfortant, 0.5)
  await rawDb.query("update envies set version = 'ancienne' where recette_id = $1", [a])
  assert.equal((await rangs(f.jeton)).recettes[a], undefined)
  assert.equal((await rawDb.query<{ version: string }>("select version from envies where recette_id = $1", [b]))[0].version, VERSION)
})

test("a catalogue recipe copied by editing it keeps its envies", async () => {
  const f = await newFoyer("Famille Copie", "Alex")
  const contenu = recette("Gratin du catalogue", "française")
  const { id: origine } = await auCatalogue(contenu)
  await etiqueter(rawDb, origine, ["reconfortant"])
  // les rangs se comparent entre recettes du foyer : une autre, pas réconfortante
  await etiqueter(rawDb, await creer(f.jeton, "Salade fraîche"), ["frais_leger"])
  const copie = (await call("PUT", `/recettes/${origine}`, { ...contenu, portions: 6 }, f.jeton)).body.id
  assert.notEqual(copie, origine)
  assert.equal((await rangs(f.jeton)).recettes[copie]?.reconfortant, 1)
})

test("the cravings offered to compose the week are named in the language of the app, whatever the season", async () => {
  const f = await newFoyer()
  const lues = async (langue: string) => (await (await app.request("/semaines/2026-W47", { headers: { authorization: `Bearer ${f.jeton}`, "accept-language": langue } })).json()).envies
  assert.deepEqual((await lues("en-GB")).slice(0, 2), [{ id: "reconfortant", libelle: "Comforting" }, { id: "gourmand", libelle: "Indulgent" }])
  assert.deepEqual((await lues("fr")).slice(0, 2), [{ id: "reconfortant", libelle: "Réconfortant" }, { id: "gourmand", libelle: "Gourmand" }])
  for (const mois of [1, 4, 7, null]) for (const { id, libelle } of pucesDuMois(mois, "en")) assert.notEqual(libelle, id, `${id} n'a pas de nom anglais`)
})

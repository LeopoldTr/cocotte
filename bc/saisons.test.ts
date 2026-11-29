import assert from "node:assert/strict"
import { test } from "node:test"
import { reel } from "./fixtures.ts"
import { horsSaison, moisSaison, produitsDuMois, saison } from "./saisons.ts"

test("le mois de saison suit l'hémisphère, et disparaît sous les tropiques", () => {
  assert.deepEqual([moisSaison(11, null), moisSaison(11, "FR"), moisSaison(11, "AU"), moisSaison(9, "CL"), moisSaison(11, "RE"), moisSaison(11, "SN")], [11, 11, 5, 3, null, null])
})

test("le calendrier de France ne vaut qu'en métropole ; ailleurs le prompt ne dit que le lieu", () => {
  assert.ok(produitsDuMois(reel, 11).includes("potimarron"))
  assert.ok(!produitsDuMois(reel, 11).includes("tomate"))
  assert.deepEqual(saison(reel, 11, null).dans, null)
  assert.deepEqual(saison(reel, 11, "FR").produits, produitsDuMois(reel, 11))
  assert.deepEqual(saison(reel, 11, "MQ"), { dans: "en Martinique", produits: [] })
  assert.deepEqual(saison(reel, 11, "CA"), { dans: "au Canada", produits: [] })
})

test("un ingrédient frais est hors saison hors de ses mois ; sans calendrier ni saison connue, jamais", () => {
  const noms = ["tomate", "potimarron", "pomme de terre à chair ferme", "riz basmati"]
  assert.deepEqual(horsSaison(noms, reel, 11), ["tomate"])
  assert.deepEqual(horsSaison(noms, reel, 8), ["potimarron"])
  assert.deepEqual(horsSaison(noms, reel, null), [])
})


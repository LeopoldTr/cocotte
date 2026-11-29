import { test } from "node:test"
import assert from "node:assert/strict"
import { catalog } from "./fixtures.ts"
import { distance, principaux, structure, structureConcept, techniques } from "./structure.ts"

const r = (ingredients: [string, number][], etapes: string[]) => ({ ingredients: ingredients.map(([nom, qte]) => ({ nom, qte, unite: "g" })), etapes: etapes.map((texte) => ({ texte })) })
const gratin = r([["aubergine", 600], ["bœuf haché 15 %", 400], ["cumin", 5]], ["Couper les aubergines", "Enfourner 40 min à 180 °C"])

test("techniques are read from the step text, accents and case aside", () => {
  assert.deepEqual(techniques("Faire revenir l'oignon puis ENFOURNER, laisser mijoter"), ["four", "mijote", "saute"])
  assert.deepEqual(techniques("Poêler les légumes"), ["saute"])
})

test("two dishes are compared on canonical ingredients by mass, not on their title", () => {
  const renomme = r([["aubergines", 580], ["bœuf haché 15 %", 420]], ["Enfourner 35 min"])
  const autre = r([["saumon", 500], ["riz basmati", 300]], ["Cuire le riz", "Poêler le saumon"])
  assert.ok(distance(structure(gratin, catalog), structure(renomme, catalog)) < 0.1)
  assert.ok(distance(structure(gratin, catalog), structure(autre, catalog)) > 0.9)
  // le placard (cumin) pèse peu : il ne rapproche pas deux plats
  assert.ok(structure(gratin, catalog).poids.cumin < 0.01)
})

test("a concept compares with the main ingredients of a written recipe", () => {
  const concept = structureConcept({ ingredients: ["aubergine", "bœuf haché 15 %"], technique: "gratiné au four" }, catalog)
  assert.equal(distance(concept, principaux(structure(gratin, catalog), 2)), 0)
  assert.equal(distance(concept, concept), 0)
})

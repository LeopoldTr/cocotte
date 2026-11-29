import { test } from "node:test"
import assert from "node:assert/strict"
import { has, norm } from "./commun.ts"

test("norm folds ligatures, accents, case and typographic apostrophes", () => {
  assert.equal(norm("Bœuf haché à l’ail"), "boeuf hache a l ail")
})

test("has matches at word start only", () => {
  assert.equal(has("Chili au chorizo", "riz"), false)
  assert.equal(has("Burgers maison", "burger"), true)
  assert.equal(has("Persil plat frais", "persil plat"), true)
})

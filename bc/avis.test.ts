import { test } from "node:test"
import assert from "node:assert/strict"
import { avisFoyer } from "./avis.ts"

test("a recipe is a household match once every voting member likes it", () => {
  assert.equal(avisFoyer([{ membre: "A", avis: "aime" }], ["A"]), "match")
  assert.equal(avisFoyer([{ membre: "A", avis: "aime" }, { membre: "B", avis: "aime" }], ["A", "B"]), "match")
  assert.equal(avisFoyer([{ membre: "A", avis: "aime" }], ["A", "B"]), "a_convaincre")
  assert.equal(avisFoyer([{ membre: "A", avis: "aime" }, { membre: "B", avis: "passe" }], ["A", "B"]), null)
  assert.equal(avisFoyer([], ["A", "B"]), null)
  // un enfant sans téléphone ne vote pas
  assert.equal(avisFoyer([{ membre: "A", avis: "aime" }, { membre: "Enfant", avis: "passe" }], ["A"]), "match")
})

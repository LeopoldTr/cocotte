import { test } from "node:test"
import assert from "node:assert/strict"
import { affinite, gout, ordonner } from "./gouts.ts"

const rangs = {
  mijote: { reconfortant: 0.9, frais_leger: 0.1, boite: 0.9 },
  curry: { reconfortant: 0.8, frais_leger: 0.2, boite: 0.9 },
  salade: { reconfortant: 0.1, frais_leger: 0.9, boite: 0.1 },
}

test("the household taste is the rank gap between what it likes and what it rejects, context cravings left out, and stays shy with few signals", () => {
  const g = gout([{ id: "mijote", poids: 1 }, { id: "curry", poids: 1 }, { id: "salade", poids: -1 }], rangs)
  assert.ok(g.reconfortant > 0 && g.frais_leger < 0)
  assert.equal(g.boite, undefined)
  // 3 avis sur 11 : la moitié de l'écart brut serait déjà trop sûre
  assert.ok(g.reconfortant < 0.3, String(g.reconfortant))
  const beaucoup = gout(Array.from({ length: 40 }, (_, i) => ({ id: i % 2 ? "mijote" : "salade", poids: i % 2 ? 1 : -1 }) as const), rangs)
  assert.ok(beaucoup.reconfortant > 0.6, String(beaucoup.reconfortant))
  // un avis sur une recette pas encore notée ne compte pas
  assert.deepEqual(gout([{ id: "inconnue", poids: 1 }], rangs), {})
  assert.ok(affinite(g, rangs.mijote) > 0 && affinite(g, rangs.salade) < 0)
  assert.equal(affinite(g, undefined), 0)
})

test("the discover deck follows the taste within each priority group, and one card in five stays random", () => {
  const xs = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]
  const score = (x: string) => xs.indexOf(x)
  // un seul groupe : par goût (j, i, h…) sauf la 5e et la 10e, prises dans l'ordre reçu parmi celles qui restent
  assert.deepEqual(ordonner(xs, () => 0, score), ["j", "i", "h", "g", "a", "f", "e", "d", "c", "b"])
  // le groupe prioritaire passe toujours devant, même face au goût
  const groupe = (x: string) => (x === "a" || x === "b" ? 0 : 1)
  assert.deepEqual(ordonner(xs, groupe, score).slice(0, 2), ["b", "a"])
})

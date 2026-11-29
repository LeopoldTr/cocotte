import assert from "node:assert/strict"
import { test } from "node:test"
import { calibrage, mediane } from "./calibrage.ts"

const w = (estime: number | null, depense: number | null) => ({ estime, depense })

test("mediane : impaire, paire", () => {
  assert.equal(mediane([3, 1, 2]), 2)
  assert.equal(mediane([4, 1, 2, 3]), 2.5)
})

test("calibrage : moins de 2 semaines complètes, facteur 1", () => {
  assert.deepEqual(calibrage([]), { facteur: 1, semaines: 0 })
  assert.deepEqual(calibrage([w(100, 120), w(100, null), w(null, 90), w(0, 50)]), { facteur: 1, semaines: 1 })
})

test("calibrage : médiane des ratios, arrondie à 2 décimales", () => {
  assert.deepEqual(calibrage([w(100, 110), w(90, 100)]), { facteur: 1.11, semaines: 2 })
  assert.deepEqual(calibrage([w(100, 112), w(100, 105), w(100, 130)]), { facteur: 1.12, semaines: 3 })
})

test("calibrage : une semaine aberrante ne tire pas la médiane", () => {
  assert.deepEqual(calibrage([w(100, 104), w(100, 400), w(100, 106), w(100, 20), w(100, 105)]).facteur, 1.05)
})

test("calibrage : borné entre 0,7 et 1,5", () => {
  assert.equal(calibrage([w(100, 300), w(100, 250)]).facteur, 1.5)
  assert.equal(calibrage([w(100, 30), w(100, 50)]).facteur, 0.7)
})

test("calibrage : seules les 6 semaines complètes les plus récentes comptent", () => {
  const recentes = Array.from({ length: 6 }, () => w(100, 90))
  assert.deepEqual(calibrage([...recentes, w(100, 150), w(100, 150), w(100, 150)]), { facteur: 0.9, semaines: 6 })
})

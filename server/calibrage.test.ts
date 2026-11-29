import { test } from "node:test"
import assert from "node:assert/strict"
import { call, newFoyer, recette } from "./fixtures.ts"

test("calibrage : le coût de l'aperçu et le contrôle du budget suivent les dépenses réelles des semaines passées", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Calibrée", "levantine", { portions: 4 }), f.jeton)).body
  const semaine = async (s: string) => (await call("GET", `/semaines/${s}`, undefined, f.jeton)).body
  const choisir = (s: string) => call("PUT", `/semaines/${s}/recettes/${r.id}`, { portions: 4 }, f.jeton)
  await choisir("2026-W42")
  const brut = (await semaine("2026-W42")).apercu.cout
  assert.deepEqual((await semaine("2026-W42")).calibrage, { facteur: 1, semaines: 0 })
  for (const [s, ratio] of [["2026-W40", 1.2], ["2026-W41", 1.25]] as const) {
    await choisir(s)
    const estime = (await call("POST", `/semaines/${s}/plan`, {}, f.jeton)).body.menu.estime
    assert.equal(estime, brut)
    await call("PUT", `/semaines/${s}/depense`, { montant: Math.round(estime * ratio * 100) / 100 }, f.jeton)
  }
  // une semaine plus récente ne compte pas pour celle d'avant
  assert.deepEqual((await semaine("2026-W41")).calibrage, { facteur: 1, semaines: 1 })
  await call("PUT", "/foyer/reglages", { budget_max: Math.round(brut * 1.1) }, f.jeton)
  const w = await semaine("2026-W42")
  assert.equal(w.calibrage.semaines, 2)
  assert.ok(Math.abs(w.calibrage.facteur - 1.23) < 0.011)
  assert.equal(w.apercu.cout, Math.round(brut * w.calibrage.facteur * 100) / 100)
  // le coût brut tenait dans le budget, le coût ajusté non
  assert.equal(w.apercu.controles.find((c: any) => c.cle === "budget").ok, false)
  // le menu validé garde son estime brute
  assert.equal((await call("POST", "/semaines/2026-W42/plan", {}, f.jeton)).body.menu.estime, brut)
})

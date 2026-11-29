import { test } from "node:test"
import assert from "node:assert/strict"
import { call, newFoyer, recette } from "./fixtures.ts"

test("progression : une semaine planifiée attend sa dépense, puis compte si elle tient dans le budget", async () => {
  const f = await newFoyer()
  await call("PUT", "/foyer/reglages", { budget_max: 80 }, f.jeton)
  const r = (await call("POST", "/recettes", recette("Bilan", "levantine", { portions: 4 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W46/recettes/${r.id}`, { portions: 4 }, f.jeton)
  await call("POST", "/semaines/2026-W46/plan", {}, f.jeton)
  const avant = (await call("GET", "/progression?mois=2026-11", undefined, f.jeton)).body
  assert.deepEqual([avant.objectif, avant.dans_budget, avant.a_renseigner, avant.marge], [5, 0, 1, 0])
  assert.deepEqual(avant.semaines.map((s: any) => s.semaine), ["2026-W45", "2026-W46", "2026-W47", "2026-W48", "2026-W49"])
  await call("PUT", "/semaines/2026-W46/depense", { montant: 72.5 }, f.jeton)
  const apres = (await call("GET", "/progression?mois=2026-11", undefined, f.jeton)).body
  assert.deepEqual([apres.dans_budget, apres.a_renseigner, apres.marge], [1, 0, 7.5])
  assert.deepEqual(apres.semaines[1], { semaine: "2026-W46", etat: "dans_budget", budget: 80, depense: 72.5 })
})

test("progression : le mois par défaut est celui de l'horloge, un mois mal formé est refusé", async () => {
  const f = await newFoyer()
  assert.equal((await call("GET", "/progression", undefined, f.jeton)).body.mois, "2026-09")
  assert.equal((await call("GET", "/progression?mois=2026-13", undefined, f.jeton)).status, 400)
  assert.equal((await call("GET", "/progression?mois=2026-11", undefined, undefined)).status, 401)
})

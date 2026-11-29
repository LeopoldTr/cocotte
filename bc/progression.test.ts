import assert from "node:assert/strict"
import { test } from "node:test"
import { bilan, bilanMois, semainesDuMois } from "./progression.ts"
import type { Menu } from "./types.ts"

const menu = { semaine: "2026-W45", params: { portions: 8, plats: 2, budget: 100 }, plats: [] } as Menu
const semaine = (s: string, depense_reelle: number | null, budget = 100, m: Menu | null = menu) => ({ semaine: s, menu: m, budget, depense_reelle })

test("semainesDuMois : les semaines dont le lundi tombe dans le mois", () => {
  assert.deepEqual(semainesDuMois("2026-11"), ["2026-W45", "2026-W46", "2026-W47", "2026-W48", "2026-W49"])
  assert.deepEqual(semainesDuMois("2026-02"), ["2026-W06", "2026-W07", "2026-W08", "2026-W09"])
})

test("bilan : sans menu, à renseigner, dans ou hors budget (le budget lui-même compte comme tenu)", () => {
  assert.equal(bilan(undefined, "2026-W45").etat, "sans_menu")
  assert.equal(bilan(semaine("2026-W45", null, 100, null), "2026-W45").etat, "sans_menu")
  assert.equal(bilan(semaine("2026-W45", null), "2026-W45").etat, "a_renseigner")
  assert.equal(bilan(semaine("2026-W45", 100), "2026-W45").etat, "dans_budget")
  assert.equal(bilan(semaine("2026-W45", 100.5), "2026-W45").etat, "hors_budget")
})

test("bilanMois : objectif = semaines du mois, marge cumulée des seules semaines renseignées", () => {
  const b = bilanMois("2026-11", [semaine("2026-W45", 87.5), semaine("2026-W46", 110), semaine("2026-W47", null), semaine("2026-W44", 10)])
  assert.deepEqual([b.objectif, b.dans_budget, b.a_renseigner, b.marge], [5, 1, 1, 2.5])
  assert.deepEqual(b.semaines.map((s) => s.etat), ["dans_budget", "hors_budget", "a_renseigner", "sans_menu", "sans_menu"])
})

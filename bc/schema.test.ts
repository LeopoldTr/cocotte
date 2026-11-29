import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { data, errs, menu, plat, roast } from "./fixtures.ts"
import type { Menu, Plat } from "./types.ts"
import { enClair } from "./problemes.ts"

test("malformed menu JSON fails loudly with schema errors, never crashes", () => {
  const cases: [string, (m: any) => void][] = [
    ["frigo_jours manquant", (m) => delete m.plats[0].frigo_jours],
    ["congelable manquant", (m) => delete m.plats[0].congelable],
    ["jours en texte", (m) => (m.plats[0].jours = ["2"])],
    ["jour hors semaine", (m) => (m.plats[0].jours = [9])],
    ["repas de mauvaise longueur", (m) => (m.plats[0].repas = ["midi", "soir"])],
    ["qte manquante", (m) => delete m.plats[0].ingredients[0].qte],
    ["qte négative", (m) => (m.plats[0].ingredients[0].qte = -1)],
    ["unité inconnue", (m) => (m.plats[0].ingredients[0].unite = "kg")],
    ["nom d'ingrédient manquant", (m) => delete m.plats[0].ingredients[0].nom],
    ["params manquant", (m) => delete m.params],
    ["budget manquant", (m) => delete m.params.budget],
    ["plats manquant", (m) => delete m.plats],
    ["cuisine manquante", (m) => delete m.plats[0].cuisine],
    ["ingredients manquant", (m) => delete m.plats[0].ingredients],
    ["fraction en texte", (m) => (m.preparations = [{ ...roast({ a: 1 }), repartition: { a: "0.5" } }])],
    ["fraction négative", (m) => (m.preparations = [roast({ a: -0.5 })])],
    ["pour manquant", (m) => delete m.session[0].pour],
    ["min négatif", (m) => (m.session[0].min = -5)],
  ]
  for (const [label, mutate] of cases) {
    const m = structuredClone(menu())
    mutate(m)
    const r = check(m, data())
    assert.ok(r.errors.map(enClair).some((e) => e.startsWith("[schéma]")), label)
  }
})

test("planned menus validate their per-service fields; old menus stay valid", () => {
  const bad = (over: Partial<Plat>, m: Partial<Menu> = {}) => errs(menu({ plats: [plat({ repas: ["midi"], ...over })], ...m }), "[schéma]").length
  assert.equal(bad({ parts: [2] }), 0)
  assert.equal(bad({ parts: [2, 1] }), 1)
  assert.equal(bad({ parts: [0.3] }), 1)
  assert.equal(bad({ mangeurs: [["a"], ["b"]] }), 1)
  assert.equal(bad({ froid: "oui" as unknown as boolean }), 1)
  assert.equal(bad({}, { decalage: 5 }), 1)
  assert.equal(bad({}, { non_couverts: [{ jour: 9, moment: "midi", mangeurs: [] }] }), 1)
  // un plat que personne ne mange n'a aucun service
  assert.equal(bad({ jours: [], repas: [], parts: [], mangeurs: [] }), 0)
})

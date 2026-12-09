import { test } from "node:test"
import assert from "node:assert/strict"
import { boites } from "./conservation.ts"
import { catalog, menu, plat } from "./fixtures.ts"
import { dateDeCuisson } from "./jour-de-cuisson.ts"

const jour = (d: Date) => d.toISOString().slice(0, 10)

// semaine 40 de 2026, plan du lundi 28 septembre : la session est le dimanche 27
test("a dish is cooked at the session, or on the evening of its cooking day", () => {
  const m = menu({ depart: 1 })
  assert.equal(jour(dateDeCuisson(m, plat())), "2026-09-27")
  assert.equal(jour(dateDeCuisson(m, plat({ jour_cuisson: 3 }))), "2026-09-30")
})

test("a week planned once under way cooks its session dishes the day before its first lunch, and labels its boxes from that day", () => {
  const tard = menu({ depart: 1, premier_repas: { jour: 4, moment: "midi" }, plats: [plat({ jours: [4, 5, 6] })] })
  assert.equal(jour(dateDeCuisson(tard, plat())), "2026-09-30")
  // un plan du jour 1 midi n'a pas de rattrapage : la session
  assert.equal(jour(dateDeCuisson(menu({ depart: 1, premier_repas: { jour: 1, moment: "midi" } }), plat())), "2026-09-27")
  // cuisiné le mercredi 30 et non à la session du dimanche : tout tient au frigo jusqu'au samedi 3
  assert.deepEqual(boites(tard, catalog).plats.map((p) => [p.frigo, p.congeler]), [["à consommer avant le samedi 3 octobre au soir", 0]])
  // la session du plan reste celle d'origine, la veille du jour 1
  assert.equal(boites(tard, catalog).session, "dimanche 27 septembre")
})

test("a week whose first served meal is a dinner cooks that very day, and labels its boxes from it", () => {
  const soir = menu({ depart: 1, premier_repas: { jour: 3, moment: "soir" }, plats: [plat({ jours: [3, 4, 5, 6], repas: ["soir", "soir", "soir", "soir"] })] })
  assert.equal(jour(dateDeCuisson(soir, plat())), "2026-09-30")
  // cuisiné le mercredi 30 : tout tient jusqu'au samedi 3 ; le compter depuis le mardi aurait congelé le samedi
  assert.deepEqual(boites(soir, catalog).plats.map((p) => [p.frigo, p.congeler]), [["à consommer avant le samedi 3 octobre au soir", 0]])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { comblerT } from "./combler.ts"
import { menu, plat } from "./fixtures.ts"
import { remplacerPlat } from "./remplacement.ts"

const plan = menu({
  semaine: "2026-W45",
  depart: 1,
  plats: [plat({ id: "a", jours: [1], repas: ["midi"], mangeurs: [["x", "y"]] })],
  session: [{ texte: "A1", min: 5, pour: ["a"], fait: true }],
  non_couverts: [{ jour: 3, moment: "midi", mangeurs: ["x", "y"] }, { jour: 3, moment: "soir", mangeurs: ["x"] }],
})
const recette = { id: "c", nom: "Dahl", cuisine: "indienne", portions: 4, choisies: 0, frigo_jours: 4, congelable: true, ingredients: [{ nom: "lentilles corail", qte: 400, unite: "g" }], etapes: [{ texte: "Cuire 400 g de lentilles corail", min: 20 }] }
const gens = [{ id: "x", part: 1 }, { id: "y", part: 0.5 }]
const avantLundi = { aujourdhui: "2026-10-30", debut: 0 }
const midi = { jour: 3, moment: "midi" as const }

test("an empty meal gets its own dish, sized for who had none, its steps last so timers and ticks keep their rank", () => {
  const { menu: m, erreurs } = comblerT(plan, midi, recette, gens, avantLundi)
  assert.deepEqual(erreurs, [])
  const p = m.plats[1]
  assert.deepEqual([p.id, p.jours, p.repas, p.parts, p.mangeurs, p.portions, p.jour_cuisson], ["c", [3], ["midi"], [1.5], [["x", "y"]], 2, undefined])
  assert.equal(p.ingredients[0].qte, 200)
  assert.deepEqual(m.session?.map((e) => [e.texte, e.fait]), [["A1", true], ["Cuire 400 g de lentilles corail", false]])
  assert.deepEqual([m.non_couverts, m.combles, m.params.plats], [[{ jour: 3, moment: "soir", mangeurs: ["x"] }], [{ ...midi, plat: "c" }], 2])
  // le retirer rend le repas vide
  assert.deepEqual(remplacerPlat(m, "c", null).menu.non_couverts, plan.non_couverts)
})

test("once the session is over, dinner is cooked that evening and lunch the evening before, never in the past", () => {
  // la session du dimanche 1er novembre est passée ; le jour 3 est le mercredi 4
  const soir = (moment: "midi" | "soir", aujourdhui: string, debut = 0) => {
    const r = comblerT(plan, { jour: 3, moment }, recette, gens, { aujourdhui, debut })
    return r.erreurs[0]?.fr ?? r.menu.plats[1].jour_cuisson
  }
  assert.deepEqual([soir("soir", "2026-11-04"), soir("midi", "2026-11-03"), soir("midi", "2026-11-01")], [3, 2, undefined])
  assert.deepEqual([soir("midi", "2026-11-04"), soir("soir", "2026-11-05"), soir("soir", "2026-11-04", 6)], Array(3).fill("trop tard pour cuisiner ce repas"))
})

test("a meal already served or a dish already in the plan is refused", () => {
  assert.equal(comblerT(plan, { jour: 1, moment: "midi" }, recette, gens, avantLundi).erreurs[0].fr, "ce repas a déjà un plat pour tout le monde")
  assert.match(comblerT(plan, midi, { ...recette, id: "a" }, gens, avantLundi).erreurs[0].fr, /est déjà au plan$/)
})

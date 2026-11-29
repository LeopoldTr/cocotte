import { test } from "node:test"
import assert from "node:assert/strict"
import { menu, plat, roast } from "./fixtures.ts"
import { remplacerPlat } from "./remplacement.ts"

const deux = menu({
  plats: [plat({ id: "a", jours: [1, 2], repas: ["midi", "midi"], mangeurs: [["x"], ["x"]] }), plat({ id: "b", nom: "Curry", jours: [1, 3], repas: ["soir", "midi"], mangeurs: [["x"], ["x"]] })],
  session: [
    { texte: "A1", min: 5, pour: ["a"] },
    { texte: "B1", min: 5, pour: ["b"] },
    { texte: "A2", min: 5, pour: ["a"] },
    { texte: "B2", min: 5, pour: ["b"] },
  ],
  non_couverts: [{ jour: 3, moment: "midi", mangeurs: ["y"] }],
})
const nouvelle = { id: "c", nom: "Dahl", cuisine: "indienne", portions: 4, choisies: 2, frigo_jours: 4, congelable: true, ingredients: [{ nom: "lentilles corail", qte: 400, unite: "g" }], etapes: [{ texte: "Cuire 400 g de lentilles corail", min: 20 }] }

test("the new recipe takes the dish's meals and portions, scaled, and its steps take the first old step's place", () => {
  const { menu: m, erreurs } = remplacerPlat(deux, "b", nouvelle)
  assert.deepEqual(erreurs, [])
  const c = m.plats[1]
  assert.deepEqual([c.id, c.jours, c.repas, c.portions, c.ingredients], ["c", [1, 3], ["soir", "midi"], 2, [{ nom: "lentilles corail", qte: 200, unite: "g" }]])
  assert.deepEqual(m.session?.map((e) => e.texte), ["A1", "Cuire 400 g de lentilles corail", "A2"])
  assert.deepEqual(m.session?.[1].gestes?.[0][1], { qte: 400, unite: "g" })
})

test("a removed dish leaves its meals uncovered, merged with those already uncovered", () => {
  const { menu: m } = remplacerPlat(deux, "b", null)
  assert.deepEqual(m.plats.map((p) => p.id), ["a"])
  assert.deepEqual(m.session?.map((e) => e.texte), ["A1", "A2"])
  assert.deepEqual(m.non_couverts, [
    { jour: 1, moment: "soir", mangeurs: ["x"] },
    { jour: 3, moment: "midi", mangeurs: ["x", "y"] },
  ])
  assert.deepEqual(m.params, { ...deux.params, plats: 1, portions: 2 })
})

test("a started dish, a step or a roast shared with another dish, or a recipe already in the plan is refused", () => {
  const coche = { ...deux, session: deux.session?.map((e) => (e.texte === "B2" ? { ...e, fait: true } : e)) }
  assert.deepEqual(remplacerPlat(coche, "b", null).erreurs, ["Curry est commencée : une de ses étapes est cochée"])
  const partagee = { ...deux, session: [...(deux.session ?? []), { texte: "Les deux", min: 5, pour: ["a", "b"] }] }
  assert.match(remplacerPlat(partagee, "b", null).erreurs[0], /^Curry partage une préparation avec un autre plat/)
  assert.match(remplacerPlat({ ...deux, preparations: [roast({ b: 1 })] }, "b", null).erreurs[0], /partage une préparation/)
  assert.deepEqual(remplacerPlat(deux, "b", { ...nouvelle, id: "a", nom: "Dinde au riz" }).erreurs, ["Dinde au riz est déjà au plan"])
  assert.deepEqual(remplacerPlat(deux, "z", null).erreurs, ["recette absente du plan validé"])
})

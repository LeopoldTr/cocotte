import { test } from "node:test"
import assert from "node:assert/strict"
import { chercher, type Choisi, type Essai, type PlatCandidat } from "./recherche.ts"

const plat = (id: string, cout: number, over: Partial<PlatCandidat> = {}): PlatCandidat => ({ id, congelable: true, frigo_jours: 3, cout_portion: cout, ...over })
const menu = { semaine: "2026-W50", params: { portions: 8, plats: 2, budget: 30 }, plats: [] }
// un faux plan : le coût suit les plats, et un plat non congelable laisse quelqu'un sans repas le septième soir
const evaluer = (choix: Choisi<PlatCandidat>[]): Essai => ({
  menu: { ...menu, non_couverts: choix.some((c) => !c.plat.congelable) ? [{ jour: 7, moment: "soir", mangeurs: ["a"] }] : [] },
  cout: choix.reduce((s, c) => s + c.portions * c.plat.cout_portion, 0),
  bloquantes: [],
})
const recherche = { objectif: 8, pas: [2], budget: 30, evaluer }
const ids = (r: ReturnType<typeof chercher>) => ("choix" in r ? r.choix.map((c) => c.plat.id) : r.blocage.fr)

test("an uncovered meal replaces the dish that does not freeze, not the most expensive one", () => {
  const [cher, salade, soupe] = [plat("cher", 5), plat("salade", 1, { congelable: false }), plat("soupe", 2)]
  assert.deepEqual(ids(chercher(recherche, [[cher, salade]], [cher, salade, soupe], 2)), ["cher", "soupe"])
})

test("over budget, the most expensive dish gives way to a cheaper one", () => {
  const [cher, moyen, soupe] = [plat("cher", 9), plat("moyen", 3), plat("soupe", 2)]
  assert.deepEqual(ids(chercher(recherche, [[cher, moyen]], [cher, moyen, soupe], 2)), ["soupe", "moyen"])
})

test("nothing fits: the answer names the constraint, and no fewer dishes than asked for are served", () => {
  const [a, b] = [plat("a", 9), plat("b", 9)]
  assert.match(ids(chercher(recherche, [[a, b]], [a, b], 2)) as string, /budget de 30,00 € est trop bas.*72,00 €/)
  const salades = [plat("s", 1, { congelable: false }), plat("t", 1, { congelable: false })]
  assert.match(ids(chercher(recherche, [salades], salades, 2)) as string, /restent sans plat \(dimanche soir\)/)
  assert.match(ids(chercher(recherche, [[]], [], 0)) as string, /aucune recette ne convient/)
})

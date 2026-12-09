import { test } from "node:test"
import assert from "node:assert/strict"
import { data, foyer, menu, personne, plat, warns } from "./fixtures.ts"
import type { Mangeur, Menu } from "./types.ts"

// Un soir de cuisson mal choisi se signale sans bloquer, avec la recette, le soir et pourquoi
const grille = (f: (i: number) => boolean) => Array.from({ length: 14 }, (_, i) => (f(i) ? ("maison" as const) : null))
const mangeur = (nom: string, repas: Mangeur["repas"], part = 1): Mangeur => ({ ...personne(nom), id: nom, part, repas, micro_ondes: true })
// la grille de chacun part du lundi midi ; le plan de depart 7 commence le dimanche
const soirs = (m: Menu, personnes: Mangeur[]) => warns(m, "[soir]", data({ foyer: { ...foyer, personnes } }))

test("an evening nobody has dinner at home is named, with its recipe", () => {
  // personne le samedi soir (case 11) ; jour 7 d'un plan qui part du dimanche
  const absents = [mangeur("a", grille((i) => i !== 11)), mangeur("b", grille((i) => i !== 11))]
  const m = menu({ depart: 7, plats: [plat({ jour_cuisson: 7, jours: [7], repas: ["soir"] })] })
  assert.deepEqual(soirs(m, absents), ["[soir] Dinde au riz : cuisinée samedi soir, mais personne ne dîne à la maison ce soir-là"])
  assert.deepEqual(soirs(menu({ depart: 7, plats: [plat({ jour_cuisson: 6, jours: [6], repas: ["soir"] })] }), absents), [])
})

test("an evening too late for its portions says how many can still be served before it stops keeping", () => {
  const seul = [mangeur("a", grille(() => true))]
  // vendredi soir d'un plan du lundi : dîner du vendredi, samedi et dimanche, soit 5 repas
  const m = menu({ plats: [plat({ portions: 8, jour_cuisson: 5, jours: [5], repas: ["soir"] })] })
  assert.deepEqual(soirs(m, seul), ["[soir] Dinde au riz : 8 portions cuisinées vendredi soir, mais seulement 5 à servir d'ici dimanche soir"])
  // 5 portions tiennent dans ces 5 repas ; une recette de session n'est jamais concernée
  assert.deepEqual(soirs(menu({ plats: [plat({ portions: 5, jour_cuisson: 5, jours: [5], repas: ["soir"] })] }), seul), [])
  assert.deepEqual(soirs(menu({ plats: [plat({ portions: 8 })] }), seul), [])
  // non congelable, cuisinée lundi soir : elle ne se garde que jusqu'au jeudi
  assert.deepEqual(soirs(menu({ plats: [plat({ portions: 10, jour_cuisson: 1, jours: [1], repas: ["soir"] })] }), seul), ["[soir] Dinde au riz : 10 portions cuisinées lundi soir, mais seulement 7 à servir d'ici jeudi soir, après quoi elle ne se garde plus"])
})

test("the household file of the CLI, without anyone's meals, raises nothing", () => {
  assert.deepEqual(warns(menu({ plats: [plat({ portions: 8, jour_cuisson: 5, jours: [5], repas: ["soir"] })] }), "[soir]"), [])
})

test("an evening before the first meal served of a week planned midway is already past", () => {
  const seul = [mangeur("a", grille(() => true))]
  const chili = (jour_cuisson: number) => menu({ premier_repas: { jour: 3, moment: "soir" }, plats: [plat({ portions: 4, jour_cuisson, jours: [3], repas: ["soir"] })] })
  assert.deepEqual(soirs(chili(1), seul), ["[soir] Dinde au riz : cuisinée lundi soir, déjà passé : la semaine ne sert qu'à partir de mercredi soir"])
  assert.deepEqual(soirs(chili(3), seul), [])
})

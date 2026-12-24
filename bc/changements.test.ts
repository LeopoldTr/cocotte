import { test } from "node:test"
import assert from "node:assert/strict"
import { avantDepart, changements } from "./changements.ts"
import { creneauDe } from "./sejours.ts"
import type { Habitue, Sejour } from "./sejours.ts"
import type { Catalog, Menu } from "./types.ts"

const NOMS = new Map([["a", "Alex"], ["z", "Zoé"]])
// semaine 2026-W41 à partir du lundi 5 octobre : Alex et Zoé, lundi soir et mardi midi
const menu = (over: Partial<Menu> = {}) =>
  ({ semaine: "2026-W41", depart: 1, plats: [{ id: "p", nom: "Dahl", congelable: true, frigo_jours: 4, ingredients: [], jours: [1, 2], repas: ["soir", "midi"], mangeurs: [["a", "z"], ["a", "z"]], portions: 4 }], ...over }) as unknown as Menu
const mange = (id: string, cases: number[]) => ({ id, nom: id, repas: Array.from({ length: 14 }, (_, i) => (cases.includes(i) ? "maison" : null)) }) as any

test("the validated plan is compared with who is there now, person by person", () => {
  const vus = changements(menu(), [mange("a", [1, 2]), mange("z", [2, 3])], NOMS, 0)
  assert.deepEqual(vus.map((c) => [c.nom, c.en_moins, c.en_plus, c.textes.map((x) => x.fr)]), [["Zoé", 1, 1, ["Zoé ne sera pas là : 1 repas en trop, lundi soir", "Zoé sera là : 1 repas à prévoir, mardi soir"]]])
  assert.deepEqual(vus[0].textes.map((x) => /Zoé/.test(x.en) && x.en !== x.fr), [true, true])
})

test("meals already past, people no longer in the household and plans without names say nothing", () => {
  assert.deepEqual(changements(menu(), [mange("a", [2]), mange("z", [2])], NOMS, 2), [])
  assert.deepEqual(changements(menu(), [mange("a", [1, 2])], new Map([["a", "Alex"]]), 0), [])
  const ancien = menu()
  delete ancien.plats[0].mangeurs
  assert.deepEqual(changements(ancien, [], NOMS, 0), [])
})

test("a meal nobody could be served still counts as planned", () => {
  const m = menu({ non_couverts: [{ jour: 3, moment: "midi", mangeurs: ["a"] }] } as Partial<Menu>)
  assert.deepEqual(changements(m, [mange("a", [1, 2, 4]), mange("z", [1, 2])], NOMS, 0), [])
})

const habitue = (...ailleurs: Sejour[]) => ({ id: "a", nom: "Alex", repas: Array(14).fill("maison"), presence: { ici: null, ailleurs } }) as unknown as Habitue
const t: Sejour = { id: "t", debut: { jour: "2026-10-07", moment: "midi" }, fin: { jour: "2026-10-09", moment: "midi" } }
const article = (nom: string, garde_jours: number | null, derniere_cuisson: string | null = null) => ({ nom, garde_jours, derniere_cuisson })
const frigo = (over: Partial<Parameters<typeof avantDepart>[0]> = {}) =>
  avantDepart({
    menu: menu(), achat: "2026-10-04", habitues: [habitue(t)], prochain: creneauDe({ jour: "2026-10-05", moment: "midi" }), catalogue: {} as Catalog,
    rapport: { planning: [], restes: [{ nom: "crème", quantite: "10 cl" }], courses: [article("crème", 20, "2026-10-05"), article("salade", 4), article("riz", null), article("poulet", 2, "2026-10-05"), article("yaourts", 30)] } as any,
    coches: ["crème", "salade", "riz", "poulet"].map((nom) => ({ nom, peremption: nom === "crème" ? "2026-10-08" : null })), ...over,
  })

test("what will not last until the return: the date read on the pack first, then the usual keeping time", () => {
  // le poulet est déjà cuisiné, le riz se garde, les yaourts n'ont pas été achetés
  assert.deepEqual(frigo(), { depart: t.debut, retour: { jour: "2026-10-09", moment: "soir" }, plats: [], articles: [{ nom: "crème", quantite: "10 cl", jusqu_au: "2026-10-08" }, { nom: "salade", quantite: null, jusqu_au: "2026-10-08" }] })
})

test("nothing to finish when someone stays, once gone, or when all of it lasts", () => {
  assert.equal(frigo({ habitues: [habitue(t), habitue()] }), null)
  assert.equal(frigo({ prochain: creneauDe({ jour: "2026-10-08", moment: "midi" }) }), null)
  assert.equal(frigo({ coches: [{ nom: "riz", peremption: null }] }), null)
  assert.equal(frigo({ habitues: [habitue()] }), null)
})

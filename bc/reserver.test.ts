import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { echangerT, est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { catalog, data } from "./fixtures.ts"
import { planifier } from "./planning.ts"
import type { Choix } from "./planning.ts"
import { replanifier } from "./replanifier.ts"
import { servicesDe } from "./passe.ts"
import type { Mangeur, Menu } from "./types.ts"

const gens = (...ids: string[]): Mangeur[] => ids.map((id) => ({ id, nom: id, part: 1, micro_ondes: true, repas: Array(14).fill("maison"), regime: "omnivore", sans_porc: false, allergenes: [], exclus: [], a_eviter: [] }))
const recette = (id: string, choisies: number): Choix => ({ id, nom: `Plat ${id}`, cuisine: "levantine", portions: 2, choisies, ingredients: [{ nom: "riz basmati", qte: 160, unite: "g" }], frigo_jours: 4, congelable: true, etapes: [{ texte: "Cuire le riz", min: 20 }] })
const refaire = (avant: Menu | null, choix: Choix[], personnes: Mangeur[], { debut = 0, peut = () => true }: { debut?: number; peut?: (c: Choix, ids: string[]) => boolean } = {}) =>
  replanifier(avant, { catalogue: catalog, choix, personnes, depart: 1, debut, peut, planifie: (xs, qui) => planifier({ semaine: "2026-W45", budget: 100, choix: xs, personnes: qui, debut, depart: 1, catalogue: catalog }) }, (m) => check(m, data()))
const table = (m: Menu, r: Repas) => m.plats.flatMap(servicesDe).filter((x) => est(r, x.r)).map((x) => `${x.plat}:${x.mangeurs.toSorted().join("")}`).sort().join(" ")
const echange = (m: Menu, a: Repas, b: Repas) => {
  const r = echangerT(m, a, b, catalog)
  assert.deepEqual(r.erreurs, [])
  return r.menu
}
const midi = (jour: number): Repas => ({ jour, moment: "midi" })
const soir = (jour: number): Repas => ({ jour, moment: "soir" })

const trois = gens("x", "y", "z")
const choix = ["a", "b", "c", "d"].map((id) => recette(id, 6))
const arrange = () => echange(echange(refaire(null, choix, trois), soir(4), midi(6)), midi(2), soir(2))
const echangees = [midi(2), soir(2), soir(4), midi(6)]

test("cutting the portions of one dish leaves the swapped meals of the others to the same people", () => {
  const avant = arrange()
  for (const { id } of choix) {
    const apres = refaire(avant, choix.map((c) => (c.id === id ? { ...c, choisies: 3 } : c)), trois)
    const autres = echangees.filter((r) => !table(avant, r).startsWith(id))
    assert.deepEqual(autres.map((r) => table(apres, r)), autres.map((r) => table(avant, r)), id)
    // il en reste pour un repas : le premier échangé avec ce plat le garde
    const siens = echangees.filter((r) => table(avant, r).startsWith(id))
    if (siens.length) assert.equal(table(apres, siens[0]), table(avant, siens[0]), id)
    const p = apres.plats.find((x) => x.id === id)
    assert.deepEqual([p?.portions, p?.ingredients[0].qte, p?.parts?.reduce((n, x) => n + x, 0)], [3, 240, 3])
  }
})

test("someone who joins the table shares the swapped dish, one line per dish and meal", () => {
  const deux = refaire(null, choix.map((c) => ({ ...c, choisies: 4 })), gens("x", "y"))
  const avant = echange(echange(deux, midi(1), soir(2)), soir(1), midi(2))
  const apres = refaire(avant, choix, trois)
  for (const r of [midi(1), soir(1), midi(2), soir(2)]) assert.equal(table(apres, r), table(avant, r).replace("xy", "xyz"))
  for (const p of apres.plats) assert.equal(new Set(p.jours.map((j, k) => `${j} ${p.repas?.[k]}`)).size, p.jours.length)
})

test("someone who joins takes neither the only dish of another, nor a meal already past", () => {
  const vege = (c: Choix, ids: string[]) => c.id === "v" || !ids.includes("x")
  const [v, d] = [{ ...recette("v", 14), nom: "Végé" }, { ...recette("d", 14), ingredients: [{ nom: "filet de dinde", qte: 260, unite: "g" }] }]
  const table2 = gens("x", "y").map((p) => (p.id === "x" ? { ...p, exclus: ["filet de dinde"] } : p))
  const avant = echange(refaire(null, [v, d], table2, { peut: vege }), midi(1), soir(2))
  const apres = refaire(avant, [v, { ...d, choisies: 28 }], [...table2, ...gens("z")], { peut: vege })
  assert.ok(![midi(1), soir(2)].some((r) => /v:\w*z/.test(table(apres, r))), "z ne prend pas le plat de x")
  assert.ok(!apres.non_couverts?.some((n) => n.mangeurs.includes("x")))

  const deux = refaire(null, [recette("a", 10), recette("b", 10)], gens("x", "y"))
  const passe = refaire(echange(deux, midi(1), soir(1)), [recette("a", 10), recette("b", 10)], trois, { debut: 4 })
  for (const r of [midi(1), soir(1)]) assert.doesNotMatch(table(passe, r), /z/)
})

test("one swap that no longer holds does not undo the others", () => {
  const seul = gens("x")
  const [a, b] = [recette("a", 4), recette("b", 3)]
  const c = { ...recette("c", 3), congelable: false, frigo_jours: 3 }
  const avant = echange(echange(refaire(null, [a, b, { ...c, jour_cuisson: 4 }], seul), midi(1), soir(1)), soir(4), soir(5))
  const apres = refaire(avant, [a, b, c], seul)
  assert.deepEqual([table(apres, midi(1)), table(apres, soir(1))], [table(avant, midi(1)), table(avant, soir(1))])
})

test("someone who leaves the table frees the swapped meals, and nobody eats twice", () => {
  const avant = arrange()
  const partis = trois.map((p) => (p.id === "z" ? { ...p, repas: p.repas.map(() => null) } : p))
  const apres = refaire(avant, choix, partis)
  assert.ok(apres.plats.every((p) => p.mangeurs?.every((qui) => !qui.includes("z"))))
  for (const jour of [1, 2, 3, 4, 5, 6, 7]) for (const r of [midi(jour), soir(jour)]) assert.ok(table(apres, r).replace(/\w:| /g, "").length <= 2)
})

import { t } from "./messages.ts"
import assert from "node:assert/strict"
import { test } from "node:test"
import { check } from "./check.ts"
import { catalog, data, menu, plat, reference } from "./fixtures.ts"
import { erreur, alerte } from "./problemes.ts"
import { apercuSemaine, bloquantes, casesCochees, couverts, departDuPlan, etiquettesBoites, foyerChange, jourUn, moisDeLaSemaine, placardAchete, totalCourses } from "./semaine.ts"

const convives = [
  { id: "p1", nom: "Léo" },
  { id: "p2", nom: "Zoé" },
]
const ligne = (nom: string, achat: string, cout: number) => ({ rayon: "Épicerie", nom, achat, cout, verifier: [], recettes: [] })
const rapport = { paid: 40.5, courses: [{ ...ligne("oignon", "2 pièces", 1), besoin: "2", surplus: false }], placard: [{ ...ligne("cumin", "1 pot", 3.333), quantite: "5 g" }, { ...ligne("riz rond", "1 kg", 2), quantite: "200 g" }] }
const ca = (nom: string, over: Partial<{ achat: string | null; par: string | null; coche: boolean; acheter: boolean; peremption: string | null }> = {}) => ({ nom, achat: null, par: null, coche: false, acheter: false, peremption: null, ...over })

test("bloquantes : seules les erreurs bloquantes restent", () => {
  const e = erreur("catalogue", t("inconnu", "unknown"))
  assert.deepEqual(bloquantes([e, alerte("budget", t("cher", "expensive"))]), [e])
})

test("couverts : repas servis sur le total, manquants nommés (id inconnu gardé tel quel)", () => {
  assert.deepEqual(couverts(null, 14, convives), { servis: 14, total: 14, manquants: [] })
  const plan = { non_couverts: [{ jour: 2, moment: "soir" as const, mangeurs: ["p2", "p9"] }] }
  assert.deepEqual(couverts(plan, 10, convives), { servis: 9, total: 10, manquants: [{ jour: 2, moment: "soir", noms: ["Zoé", "p9"] }] })
})

test("departDuPlan : le plan validé garde son jour 1, un ancien plan commence lundi, sans plan le réglage", () => {
  assert.equal(departDuPlan({ depart: 4 }, 6), 4)
  assert.equal(departDuPlan({}, 6), 1)
  assert.equal(departDuPlan(null, 6), 6)
})

test("jourUn : la date du jour 1 dans la semaine", () => {
  assert.equal(jourUn("2026-W40", 1), "2026-09-28")
  assert.equal(jourUn("2026-W40", 7), "2026-09-27")
})

test("foyerChange : seulement si le plan a une signature différente", () => {
  assert.equal(foyerChange(null, "a"), false)
  assert.equal(foyerChange({}, "a"), false)
  assert.equal(foyerChange({ signature: "a" }, "a"), false)
  assert.equal(foyerChange({ signature: "b" }, "a"), true)
})

test("placardAchete et totalCourses : le placard coché à acheter s'ajoute à la liste", () => {
  const cases = [ca("cumin", { acheter: true }), ca("oignon", { acheter: true })]
  assert.deepEqual(placardAchete(rapport, cases).map((x) => [x.nom, x.acheter]), [["cumin", true], ["riz rond", false]])
  assert.equal(totalCourses(rapport, cases), 43.83)
  assert.equal(totalCourses(rapport, []), 40.5)
})

test("casesCochees : seulement les cases cochées, a_jour faux s'il en faut plus que ce qui a été acheté", () => {
  const cases = [ca("oignon", { coche: true, achat: "2 pièces", par: "Léo" }), ca("cumin", { coche: true, achat: "2 pots" }), ca("sel", { coche: true }), ca("riz rond", { coche: true, achat: "0,5 kg" }), ca("eau")]
  assert.deepEqual(casesCochees(cases, rapport), [
    { nom: "oignon", achat: "2 pièces", par: "Léo", acheter: false, a_jour: true, peremption: null, peremption_courte: false },
    { nom: "cumin", achat: "2 pots", par: null, acheter: false, a_jour: true, peremption: null, peremption_courte: false },
    { nom: "sel", achat: null, par: null, acheter: false, a_jour: true, peremption: null, peremption_courte: false },
    { nom: "riz rond", achat: "0,5 kg", par: null, acheter: false, a_jour: false, manque: "½ kg", manque_cout: 1, peremption: null, peremption_courte: false },
  ])
  assert.equal(casesCochees(cases, null)[0].a_jour, false)
})

test("casesCochees : une date de péremption avant le dernier jour où l'article est cuisiné est trop courte", () => {
  const repas = new Map([["oignon", { premiere: "2026-12-27", derniere: "2027-01-01", dates: ["2026-12-27", "2027-01-01"], achats: ["2026-12-02"], fins: ["2027-01-01"] }]])
  const cases = [ca("oignon", { coche: true, peremption: "2026-12-30" }), ca("cumin", { coche: true, peremption: "2026-12-30" })]
  assert.deepEqual(casesCochees(cases, rapport, repas).map((x) => [x.nom, x.peremption, x.peremption_courte]), [["oignon", "2026-12-30", true], ["cumin", "2026-12-30", false]])
})

test("etiquettesBoites : nom et durées de chaque boîte", () => {
  const e = etiquettesBoites(menu(), catalog)
  assert.deepEqual(Object.keys(e[0]), ["plat", "nom", "frigo", "limite", "congelateur"])
  assert.equal(e[0].nom, "Dinde au riz")
})

test("apercuSemaine : coût calibré, durée en batch, jour 1, erreurs bloquantes et contrôles", () => {
  const plan = menu({ plats: [plat({ congelable: true })] })
  const verifie = check(plan, data())
  const a = apercuSemaine({
    semaine: "2026-W40",
    plan,
    verifie,
    facteur: 1.1,
    choix: [{ id: "r1", nom: "Dinde au riz", ingredients: plan.plats[0].ingredients, etapes: [{ texte: "Cuire dans la cocotte de 8 L" }] }],
    couverts: couverts(null, 14, convives),
    budget: 100,
    depart: 3,
    reglages: { session_max_min: 240, congelateur: null, equipement: ["four"], pays: null },
    personnes: [], data: { catalog, reference, co2: { d: 20 } },
  })
  assert.equal(a.cout, Math.round(verifie.paid * 1.1 * 100) / 100)
  assert.equal(a.session_min, 60)
  assert.equal(a.duree_batch, 35)
  assert.equal(a.articles, verifie.courses.length)
  assert.deepEqual(a.allergies, [])
  assert.equal(a.etiquettes, 0)
  assert.deepEqual(a.erreurs, bloquantes(verifie.errors))
  assert.equal(a.debut_plan, "2026-09-30")
  assert.equal(a.co2_portion, 2.6)
  assert.equal(a.co2_niveau, "eleve")
  assert.deepEqual(a.hors_saison, [])
  assert.deepEqual(
    a.controles.map((c) => c.cle),
    ["repas", "budget", "duree", "congelateur", "materiel", "allergenes", "equilibre"],
  )
  assert.equal(a.controles.find((c) => c.cle === "materiel")?.detail, "cocotte 8 L")
})

test("moisDeLaSemaine : le mois du lundi, décalé de six mois au sud, aucun sous les tropiques", () => {
  assert.equal(moisDeLaSemaine("2026-W40", null), 9)
  assert.equal(moisDeLaSemaine("2026-W40", "FR"), 9)
  assert.equal(moisDeLaSemaine("2026-W40", "AU"), 3)
  assert.equal(moisDeLaSemaine("2026-W40", "SN"), null)
})

test("apercuSemaine : budget dépassé après calibrage, erreur bloquante et repas manquant remontés", () => {
  const plan = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "truffe", qte: 10, unite: "g" }] })] })
  const verifie = check(plan, data())
  const manque = couverts({ non_couverts: [{ jour: 1, moment: "soir", mangeurs: ["p1"] }] }, 14, convives)
  const budget = Math.round(verifie.paid * 100) / 100
  const a = apercuSemaine({
    semaine: "2026-W40",
    plan,
    verifie,
    facteur: 1.5,
    choix: [{ id: "r1", nom: "Dinde au riz", ingredients: plan.plats[0].ingredients }],
    couverts: manque,
    budget,
    depart: 1,
    reglages: { session_max_min: 30, congelateur: 0, equipement: [], pays: "SN" },
    personnes: [], data: { catalog, reference, co2: {} },
  })
  assert.ok(a.cout > budget)
  assert.deepEqual(a.erreurs.map((e) => e.code), ["catalogue"])
  assert.ok(a.erreurs.every((e) => e.bloquante))
  assert.equal(a.co2_niveau, "faible")
  const ok = Object.fromEntries(a.controles.map((c) => [c.cle, c.ok]))
  assert.deepEqual(ok, { repas: false, budget: false, duree: false, congelateur: true, materiel: true, allergenes: true, equilibre: false })
  assert.equal(a.controles[0].detail, "13/14 repas · manque lundi soir (Léo)")
  assert.equal(a.controles.find((c) => c.cle === "materiel")?.detail, "aucun ustensile repéré dans les étapes")
})

import { createHash } from "node:crypto"
import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { garde } from "./conservation.ts"
import { avec, data, errs, menu, personne, plat, reel, warns } from "./fixtures.ts"
import { besoins, planifier, repartir } from "./planning.ts"
import type { Choix } from "./planning.ts"
import type { Mangeur, Menu } from "./types.ts"
import { enClair } from "./problemes.ts"

// Planning repas par repas : qui mange quoi, à quel créneau
const grille = (f: (i: number) => "maison" | "emporter" | null) => Array.from({ length: 14 }, (_, i) => f(i))

const SEMAINE = grille((i) => (i < 10 ? "maison" : null))

const SOIRS = grille((i) => (i < 10 && i % 2 ? "maison" : null))

// à la cantine le midi sauf le mercredi
const CANTINE = grille((i) => (i < 10 && (i % 2 || i === 4) ? "maison" : null))

const mangeur = (id: string, over: Partial<Mangeur> = {}): Mangeur => ({ ...personne(id), id, part: 1, repas: SEMAINE, micro_ondes: true, ...over })

const POULET = [{ nom: "blanc de poulet", qte: 500, unite: "g" }, { nom: "riz basmati", qte: 300, unite: "g" }]

const DAHL = [{ nom: "lentilles corail", qte: 300, unite: "g" }, { nom: "riz basmati", qte: 300, unite: "g" }]

const choix = (id: string, choisies: number, over: Partial<Choix> = {}): Choix => ({ id, nom: id, cuisine: id, portions: 4, choisies, ingredients: POULET, frigo_jours: 3, congelable: true, ...over })

const planifie = (cs: Choix[], personnes: Mangeur[], over: { debut?: number; depart?: number } = {}) =>
  planifier({ semaine: "2026-W42", budget: 100, choix: cs, personnes, debut: 0, depart: 1, catalogue: reel, ...over })

// « 3soir 2 a+b » : jour, moment, portions et mangeurs de chaque service d'un plat
const services = (m: Menu, id: string) => {
  const p = m.plats.find((x) => x.id === id)!
  return p.jours.map((j, k) => `${j}${p.repas![k]} ${p.parts![k]} ${p.mangeurs![k].join("+")}`)
}

const servi = (m: Menu) => m.plats.reduce((s, p) => s + p.parts!.reduce((a, b) => a + b, 0), 0)

test("a couple eats one portion each from Monday lunch to Friday dinner, nothing at the weekend, dishes alternating", () => {
  const couple = [mangeur("a"), mangeur("b")]
  assert.deepEqual(besoins(couple), { objectif: 20, pas: 2, creneaux: 10 })
  const m = planifie([choix("A", 10), choix("B", 10)], couple)
  assert.deepEqual(m.non_couverts, [])
  assert.equal(servi(m), 20)
  assert.deepEqual(services(m, "A").slice(0, 2), ["1midi 2 a+b", "2midi 2 a+b"])
  assert.deepEqual(services(m, "B")[0], "1soir 2 a+b")
  assert.ok(m.plats.every((p) => p.jours.every((j) => j <= 5)))
  assert.deepEqual(m.plats[0].ingredients[0], { nom: "blanc de poulet", qte: 1250, unite: "g" })
  assert.deepEqual(repartir(20, 4, 2), [6, 6, 4, 4])
  assert.deepEqual(repartir(26, 4, 3), [9, 6, 6, 6])
})

test("a family with school canteen: children eat at home on Wednesday lunch and every dinner, for half a portion", () => {
  const famille = [mangeur("karim"), mangeur("ines"), mangeur("yanis", { part: 0.5, repas: CANTINE }), mangeur("lina", { part: 0.5, repas: CANTINE })]
  assert.deepEqual(besoins(famille), { objectif: 26, pas: 3, creneaux: 10 })
  const m = planifie([choix("A", 13), choix("B", 13)], famille)
  assert.deepEqual(m.non_couverts, [])
  assert.equal(servi(m), 26)
  assert.deepEqual(services(m, "A").slice(0, 3), ["1midi 2 karim+ines", "2midi 2 karim+ines", "3midi 3 karim+ines+yanis+lina"])
  assert.deepEqual(services(m, "B")[0], "1soir 3 karim+ines+yanis+lina")
})

test("a vegetarian is served another dish the same evening while the others eat the chicken", () => {
  const famille = [
    mangeur("karim", { repas: SOIRS }),
    mangeur("ines", { regime: "vegetarien", repas: SOIRS }),
    mangeur("yanis", { part: 0.5, repas: SOIRS }),
    mangeur("lina", { part: 0.5, repas: SOIRS }),
  ]
  const m = planifie([choix("poulet", 10), choix("dahl", 5, { ingredients: DAHL })], famille)
  assert.deepEqual(m.non_couverts, [])
  assert.deepEqual(services(m, "poulet")[0], "1soir 2 karim+yanis+lina")
  assert.deepEqual(services(m, "dahl"), ["1soir 1 ines", "2soir 1 ines", "3soir 1 ines", "4soir 1 ines", "5soir 1 ines"])
  // le plan ne sert jamais un plat à qui ne peut pas le manger
  const d = avec(...famille)
  assert.deepEqual(errs(m, "[exclu]", d), [])
  const force = plat({ nom: "Poulet", ingredients: POULET, repas: ["soir"], parts: [2], mangeurs: [["ines", "karim"]] })
  assert.deepEqual(errs(menu({ plats: [force] }), "[exclu]", d), ["[exclu] Poulet : blanc de poulet — ines (régime végétarien)"])
})

test("a lunchbox without a microwave gets the cold dish when there is one", () => {
  const leo = mangeur("leo", { repas: grille((i) => (i < 10 ? (i % 2 ? "maison" : "emporter") : null)), micro_ondes: false })
  const m = planifie([choix("chaud", 10), choix("salade", 10, { froid: true })], [leo, mangeur("ana")])
  assert.deepEqual(m.non_couverts, [])
  const midis = m.plats.flatMap((p) => p.jours.flatMap((_, k) => (p.repas![k] === "midi" && p.mangeurs![k].includes("leo") ? [p.id] : [])))
  assert.deepEqual(midis, ["salade", "salade", "salade", "salade", "salade"])
  assert.equal(m.plats[1].froid, true)
})

test("a dish that does not freeze is eaten within its shelf life, the freezable one waits", () => {
  const m = planifie([choix("A", 16), choix("B", 4, { congelable: false, frigo_jours: 2 })], [mangeur("a"), mangeur("b")])
  assert.deepEqual(services(m, "B"), ["1midi 2 a+b", "2midi 2 a+b"])
  assert.deepEqual(errs(m, "[conservation]", avec(personne("a"), personne("b"))), [])
})

test("the same dish is never served at lunch and dinner on the same day, unless it is all someone can eat", () => {
  const jours = (m: Menu) => m.plats.flatMap((p) => p.jours.flatMap((j, k) => p.mangeurs![k].map((x) => `${j}${p.repas![k]}${x}:${p.id}`)))
  const memeJour = (m: Menu) => jours(m).filter((s) => jours(m).includes(s.replace("midi", "soir")) && s.includes("midi"))
  // B ne tient que 2 jours : plutôt des portions en trop que B le midi et le soir
  const couple = planifie([choix("A", 10), choix("B", 8, { congelable: false, frigo_jours: 2 }), choix("C", 10)], [mangeur("a"), mangeur("b")])
  assert.deepEqual(couple.non_couverts, [])
  assert.deepEqual(memeJour(couple), [])
  assert.deepEqual(services(couple, "B"), ["1midi 2 a+b", "2midi 2 a+b"])
  // ines ne mange que le dahl : elle l'a midi et soir plutôt que rien
  const ines = mangeur("ines", { regime: "vegetarien" })
  const m = planifie([choix("poulet", 10), choix("dahl", 10, { ingredients: DAHL })], [mangeur("a"), ines])
  assert.deepEqual(m.non_couverts, [])
  assert.deepEqual(services(m, "dahl").slice(0, 2), ["1midi 1 ines", "1soir 1 ines"])
})

test("shelf life is capped at 3 days for a home-cooked dish and 2 with fish", () => {
  assert.equal(garde({ frigo_jours: 4, ingredients: POULET }, reel), 3)
  assert.equal(garde({ frigo_jours: 4, ingredients: [{ nom: "pavé de saumon", qte: 300, unite: "g" }] }, reel), 2)
  assert.equal(garde({ frigo_jours: 1, ingredients: POULET }, reel), 1)
})

test("frozen portions come out the evening before each meal, only that meal's portions", () => {
  const orzo = plat({ nom: "Orzo", portions: 6, jours: [1, 4, 4], repas: ["midi", "midi", "soir"], parts: [2, 2, 2], mangeurs: [["a", "b"], ["a", "b"], ["a", "b"]], congelable: true })
  const r = check(menu({ params: { portions: 6, plats: 1, budget: 100 }, plats: [orzo] }), data())
  assert.deepEqual(r.congelateur, ["Orzo : 2 portions pour jeudi midi → sortir mercredi soir", "Orzo : 2 portions pour jeudi soir → sortir mercredi soir"])
  assert.deepEqual(r.planning.find((x) => x.jour === 4)!.repas, [
    { moment: "midi", id: "a", plat: "Orzo", parts: 2, mangeurs: ["a", "b"], congele: true },
    { moment: "soir", id: "a", plat: "Orzo", parts: 2, mangeurs: ["a", "b"], congele: true },
  ])
  assert.equal(r.planning[0].repas[0].congele, false)
})

test("a Tuesday session plans Wednesday to the next Tuesday: weekday meals rotate, shelf life counts from the session", () => {
  const couple = [mangeur("a"), mangeur("b")]
  assert.deepEqual(besoins(couple, 0, 3), { objectif: 20, pas: 2, creneaux: 10 })
  // mercredi après-midi : il reste mercredi soir, jeudi, vendredi, lundi et mardi
  assert.deepEqual(besoins(couple, 1, 3), { objectif: 18, pas: 2, creneaux: 9 })
  const m = planifie([choix("A", 6, { congelable: false }), choix("B", 14)], couple, { depart: 3 })
  assert.deepEqual([m.depart, m.decalage, m.non_couverts], [3, 0, []])
  // jours 1 à 3 (mercredi à vendredi) puis 6 et 7 (lundi, mardi) ; personne ne mange le week-end
  assert.deepEqual([...new Set(m.plats.flatMap((p) => p.jours))].sort(), [1, 2, 3, 6, 7])
  assert.ok(m.plats[0].jours.every((j) => j <= 3))
  assert.deepEqual(services(m, "B").slice(-2), ["7midi 2 a+b", "7soir 2 a+b"])
  const r = check(m, avec(personne("a"), personne("b")))
  assert.ok(r.congelateur.includes("B : 2 portions pour lundi midi → sortir dimanche soir"), r.congelateur.join("\n"))
  assert.match(r.out, /^Mer : /m)
})

test("an old plan from a Saturday session keeps its one-day shift", () => {
  const tard = plat({ jours: [3], repas: ["midi"], parts: [2], mangeurs: [["a", "b"]] })
  assert.deepEqual(errs(menu({ plats: [tard], decalage: 1 }), "[conservation]"), ["[conservation] Dinde au riz : servi mercredi mais ne tient que 3 j et ne se congèle pas"])
  assert.deepEqual(errs(menu({ plats: [tard], decalage: 0 }), "[conservation]"), [])
  assert.deepEqual(errs(menu({ plats: [tard], decalage: 0, depart: 7 }), "[conservation]"), [])
})

// sortie du planificateur d'avant les jours de session libres (decalage 0) pour le même cas : un plan du dimanche n'a gagné que depart
test("a Sunday-session plan is the same as before the free session day", () => {
  const CANTINE_SOIR = grille((i) => (i < 10 && (i % 2 || i === 4) ? "maison" : null))
  const tous = grille(() => "maison" as const)
  const m = planifier({
    semaine: "2026-W42",
    budget: 100,
    choix: [choix("A", 12), choix("B", 8, { congelable: false }), choix("C", 9, { ingredients: DAHL }), choix("D", 6, { froid: true })],
    personnes: [
      mangeur("a", { repas: tous }),
      mangeur("b", { regime: "vegetarien", micro_ondes: false, repas: grille((i) => (i % 2 ? "maison" : "emporter")) }),
      mangeur("c", { part: 0.5, repas: CANTINE_SOIR }),
    ],
    debut: 3,
    depart: 1,
    catalogue: reel,
  })
  assert.deepEqual(m.plats.map((p) => services(m, p.id)), [
    ["3soir 1.5 a+c", "4soir 1.5 a+c", "5soir 1.5 a+c", "6soir 1 a", "7soir 1 a"],
    ["2soir 1.5 a+c", "3midi 1.5 a+c"],
    ["2soir 1 b", "3midi 1 b", "3soir 1 b", "4midi 1 b", "4soir 1 b", "5midi 1 b", "5soir 1 b", "6midi 1 b", "6soir 1 b"],
    ["4midi 1 a", "5midi 1 a", "6midi 1 a", "7midi 1 a"],
  ])
  // servi à partir du mardi soir : la session, déjà passée, n'est plus la date de cuisson
  assert.deepEqual(m.premier_repas, { jour: 2, moment: "soir" })
  const sansDepart = JSON.stringify({ ...m, depart: undefined, premier_repas: undefined })
  assert.equal(createHash("sha256").update(sansDepart).digest("hex"), "05978a22e73ca82a0bc6ec3f8edf719edffa09c5a5e85dc0f0e6ff3458c40cbe")
})

test("a week started on Wednesday afternoon is served from Wednesday dinner", () => {
  const couple = [mangeur("a"), mangeur("b")]
  assert.deepEqual(besoins(couple, 5), { objectif: 10, pas: 2, creneaux: 5 })
  const m = planifie([choix("A", 10)], couple, { debut: 5 })
  assert.deepEqual(services(m, "A")[0], "3soir 2 a+b")
  assert.equal(servi(m), 10)
})

test("meals left without a dish are listed; nothing compatible blocks, too few portions only warns", () => {
  const ines = mangeur("ines", { nom: "Inès", regime: "vegetarien", repas: SOIRS })
  const karim = mangeur("karim", { nom: "Karim", repas: SOIRS })
  const m = planifie([choix("poulet", 3)], [karim, ines])
  assert.deepEqual(m.non_couverts![0], { jour: 1, moment: "soir", mangeurs: ["ines"] })
  assert.deepEqual(m.non_couverts!.at(-1), { jour: 5, moment: "soir", mangeurs: ["karim", "ines"] })
  const r = check(m, avec(karim, ines))
  assert.ok(r.errors.map(enClair).includes("[repas] lundi soir : rien pour Inès (régime végétarien)"))
  assert.ok(r.warnings.map(enClair).includes("[repas] vendredi soir : rien de prévu pour Karim"))
  assert.ok(!r.errors.map(enClair).some((e) => e.includes("Karim")))
})

test("portions nobody eats are reported", () => {
  const m = planifie([choix("A", 24)], [mangeur("a"), mangeur("b")])
  assert.ok(warns(m, "[portions]", avec(personne("a"), personne("b"))).includes("[portions] A : 4 portions de trop"))
})

// au ski à dix, du dimanche au vendredi : dîners du dimanche au jeudi, déjeuners du lundi au vendredi (grille du lundi midi au dimanche soir)
const SKI = grille((i) => ([13, 1, 3, 5, 7, 0, 2, 4, 6, 8].includes(i) ? "maison" : null))

test("a recipe cooked on its own evening is served at that dinner and the next lunch, never before, and keeps from that day", () => {
  const groupe = [...Array.from({ length: 8 }, (_, n) => mangeur(`a${n}`, { repas: SKI })), mangeur("e1", { part: 0.5, repas: SKI }), mangeur("e2", { part: 0.5, repas: SKI })]
  // non congelables : servis le vendredi depuis une session le samedi d'avant, ils seraient refusés
  const cs = [1, 2, 3, 4, 5].map((j) => choix(`J${j}`, 18, { jour_cuisson: j, congelable: false, etapes: [{ texte: "Cuire", min: 30 }] }))
  const m = planifie(cs.toReversed(), groupe, { depart: 7 })
  assert.deepEqual(m.non_couverts, [])
  for (const j of [1, 2, 3, 4, 5]) assert.deepEqual(services(m, `J${j}`).map((x) => x.split(" ").slice(0, 2).join(" ")), [`${j}soir 9`, `${j + 1}midi 9`])
  assert.equal(m.plats.find((p) => p.id === "J5")?.jour_cuisson, 5)
  assert.deepEqual(m.session?.map((st) => st.pour[0]), ["J1", "J2", "J3", "J4", "J5"])
  assert.deepEqual(check(m, avec()).errors.filter((e) => e.code === "conservation"), [])
})

test("without a cooking day nothing changes; a session dish and an evening dish share the week", () => {
  const couple = [mangeur("a"), mangeur("b")]
  assert.ok(planifie([choix("A", 10), choix("B", 10)], couple).plats.every((p) => !("jour_cuisson" in p)))
  const m = planifie([choix("A", 10), choix("B", 10, { jour_cuisson: 3 })], couple)
  assert.deepEqual(services(m, "B").slice(0, 2), ["3soir 2 a+b", "4midi 2 a+b"])
  assert.ok(m.plats[1].jours.every((j) => j >= 3))
})

test("a session dish about to spoil goes before an evening dish that can wait: nothing is lost", () => {
  // absent le midi du jour 3 : son soir est le dernier repas où S tient encore
  const seul = [mangeur("a", { repas: grille((i) => (i === 4 ? null : "maison")) })]
  const m = planifie([choix("S", 5, { congelable: false }), choix("X", 2, { jour_cuisson: 3 })], seul)
  // le soir 3, X attendu ce soir-là, congelable, passe au lendemain plutôt que de perdre la dernière portion de S
  assert.deepEqual(services(m, "S"), ["1midi 1 a", "1soir 1 a", "2midi 1 a", "2soir 1 a", "3soir 1 a"])
  assert.deepEqual(services(m, "X"), ["4midi 1 a", "4soir 1 a"])
  assert.equal(servi(m), 7)
})

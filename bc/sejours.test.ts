import { test } from "node:test"
import assert from "node:assert/strict"
import { absentsDe, convivesDe, creneauDe, etatDe, premierServi, present, prochainCreneau, repasDe, semaineAPreparer, semaineDuJour, sejourDu, sessionDuSejour } from "./sejours.ts"
import type { Habitue, Repas, Sejour } from "./sejours.ts"

const midi = (jour: string): Repas => ({ jour, moment: "midi" })
const soir = (jour: string): Repas => ({ jour, moment: "soir" })
const sejour = (id: string, debut: Repas, fin: Repas): Sejour => ({ id, debut, fin })
const habitue = (nom: string, ailleurs: Sejour[], over: Partial<Habitue> = {}): Habitue => ({
  id: nom, nom, regime: "vegetarien", sans_porc: false, allergenes: [], exclus: [], a_eviter: [], part: 1, micro_ondes: true,
  repas: Array(14).fill("maison"), presence: { ici: null, ailleurs }, ...over,
})
// semaine 2026-W41 : lundi 5 au dimanche 11 octobre
const S = "2026-W41"

test("meals are split between home and the trip with no gap and no double, at noon or in the evening", () => {
  const t = sejour("t", soir("2026-10-07"), midi("2026-10-09"))
  const maison = { ici: null, ailleurs: [t] }
  const la = { ici: t, ailleurs: [] }
  for (let c = creneauDe(midi("2026-10-05")); c < creneauDe(midi("2026-10-12")); c++) assert.notEqual(present(maison, c), present(la, c))
  assert.deepEqual([midi("2026-10-07"), soir("2026-10-07"), midi("2026-10-09"), soir("2026-10-09")].map((r) => present(maison, creneauDe(r))), [true, false, false, true])
  assert.deepEqual(repasDe(creneauDe(soir("2026-10-07"))), soir("2026-10-07"))
})

test("overlapping trips: the one starting later wins while they overlap, and the first one takes over again", () => {
  const long = sejour("a", midi("2026-10-01"), soir("2026-10-20"))
  const court = sejour("b", soir("2026-10-09"), midi("2026-10-11"))
  assert.deepEqual([soir("2026-10-08"), soir("2026-10-09"), midi("2026-10-11"), soir("2026-10-11")].map((r) => sejourDu([long, court], creneauDe(r))?.id), ["a", "b", "b", "a"])
  // deux séjours de même début : un seul gagne, quel que soit l'ordre
  const jumeau = { ...court, id: "c" }
  assert.equal(sejourDu([jumeau, court], creneauDe(soir("2026-10-10")))?.id, sejourDu([court, jumeau], creneauDe(soir("2026-10-10")))?.id)
})

test("the next meal follows Paris time across daylight saving, whatever the server's clock", () => {
  // 14 h à Paris : 12 h UTC l'été, 13 h UTC l'hiver
  assert.deepEqual(["2026-10-24T11:59:00Z", "2026-10-24T12:00:00Z", "2026-10-26T12:30:00Z", "2026-10-26T13:00:00Z", "2026-10-26T20:00:00Z", "2026-10-26T23:30:00Z"].map((d) => repasDe(prochainCreneau(new Date(d)))), [
    midi("2026-10-24"), soir("2026-10-24"), midi("2026-10-26"), soir("2026-10-26"), midi("2026-10-27"), midi("2026-10-27"),
  ])
})

test("a trip goes from upcoming to under way to over, meal by meal", () => {
  const t = { ...sejour("t", soir("2026-10-07"), midi("2026-10-09")), annule: false }
  assert.deepEqual([midi("2026-10-07"), soir("2026-10-07"), midi("2026-10-09"), soir("2026-10-09")].map((r) => etatDe(t, creneauDe(r))), ["a_venir", "en_cours", "en_cours", "fini"])
  assert.equal(etatDe({ ...t, annule: true }, creneauDe(soir("2026-10-07"))), "annule")
})

test("someone away the whole week keeps only the allergies: tastes and diet stop counting at home", () => {
  const t = sejour("t", midi("2026-10-01"), soir("2026-10-20"))
  const lina = habitue("Lina", [t], { allergenes: ["arachides"], exclus: ["coriandre"] })
  const [seule] = convivesDe([lina, habitue("Sam", [t])], S, 1)
  assert.deepEqual([seule.nom, seule.regime, seule.exclus, seule.allergenes, seule.repas.some(Boolean)], ["Lina", "omnivore", [], ["arachides"], false])
  assert.equal(convivesDe([habitue("Sam", [t])], S, 1).length, 0)
})

test("a plan that starts on Sunday reads absences at their own dates", () => {
  // jour 1 : dimanche 4 octobre ; parti du dimanche soir au lundi midi
  const absents = absentsDe([habitue("Sam", [sejour("t", soir("2026-10-04"), midi("2026-10-05"))]), habitue("Zoé", [])], S, 7)
  assert.deepEqual(absents, [{ jour: 1, moment: "soir", noms: ["Sam"], vide: false }, { jour: 2, moment: "midi", noms: ["Sam"], vide: false }])
})

test("back midweek, an empty home is served from the return, not before", () => {
  const t = sejour("t", midi("2026-10-01"), midi("2026-10-07"))
  assert.equal(premierServi([habitue("Sam", [t])], S, 1, 0), 5)
  assert.equal(premierServi([habitue("Sam", [t]), habitue("Zoé", [])], S, 1, 0), 0)
})

test("a trip opens on its first week long before leaving, and stays on its last one after", () => {
  // arrivée le dimanche 27 décembre : session la veille, plan du dimanche, deux semaines
  const d = { debut: soir("2026-12-27"), fin: midi("2027-01-05") }
  assert.deepEqual([sessionDuSejour(d), sessionDuSejour({ ...d, debut: soir("2026-12-28") })], [6, 7])
  assert.deepEqual([semaineDuJour("2026-12-27", 7), semaineDuJour("2027-01-05", 7)], ["2026-W53", "2027-W01"])
  assert.deepEqual(["2026-10-01", "2026-12-28", "2027-01-04", "2027-03-01"].map((j) => semaineAPreparer(new Date(`${j}T12:00:00Z`), 7, d)), ["2026-W53", "2026-W53", "2027-W01", "2027-W01"])
})

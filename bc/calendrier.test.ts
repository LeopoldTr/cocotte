import { test } from "node:test"
import assert from "node:assert/strict"
import { debutDuPlan, isoWeek, jourDeLaSemaine, jourDuPlan, jourParis, mondayOf, nomDuJour, semaineCible, targetWeek } from "./calendrier.ts"
import { DAY } from "./commun.ts"

test("targetWeek jumps to next week on weekends", () => {
  const cases: [Date, string][] = [
    [new Date(2026, 8, 26, 10), "2026-W40"],
    [new Date(2026, 8, 28, 0, 30), "2026-W40"],
    [new Date(2026, 8, 23, 12), "2026-W39"],
    [new Date(2026, 11, 27, 12), "2026-W53"],
    [new Date(2027, 0, 1, 12), "2026-W53"],
    [new Date(2026, 9, 26, 12), "2026-W44"],
  ]
  for (const [d, w] of cases) assert.equal(targetWeek(d), w, d.toString())
})

test("semaineCible matches the app: the next plan from 2 days before its session", () => {
  assert.equal(semaineCible(new Date(2026, 8, 24, 12), 1), "2026-W39")
  assert.equal(semaineCible(new Date(2026, 8, 25, 12), 1), "2026-W40")
  assert.equal(semaineCible(new Date(2026, 9, 14, 12), 7), "2026-W42")
  assert.equal(semaineCible(new Date(2026, 9, 15, 12), 7), "2026-W43")
  assert.equal(semaineCible(new Date(2026, 9, 21, 12), 7), "2026-W43")
  assert.equal(semaineCible(new Date(2026, 9, 25, 12), 3), "2026-W44")
  assert.equal(semaineCible(new Date(2027, 0, 1, 12), 1), "2027-W01")
})

test("mondayOf handles week 53 and week 1 across years", () => {
  assert.equal(mondayOf("2026-W53").toISOString().slice(0, 10), "2026-12-28")
  assert.equal(mondayOf("2026-W01").toISOString().slice(0, 10), "2025-12-29")
})

// isoWeek lit un instant quelconque (ex. l'horloge serveur, en UTC en Docker) : il doit toujours répondre
// pour la semaine ISO vue depuis Paris, jamais celle d'UTC.
test("isoWeek uses the Paris civil day, not UTC, near midnight", () => {
  assert.equal(isoWeek(new Date("2026-11-02T00:20:00+01:00")), "2026-W45") // lundi 00:20 CET
  assert.equal(isoWeek(new Date("2026-11-01T23:50:00+01:00")), "2026-W44") // dimanche 23:50 CET
})

test("isoWeek is stable across the DST switch", () => {
  assert.equal(isoWeek(new Date("2026-10-25T01:30:00+02:00")), "2026-W43") // dernier samedi avant le changement d'heure
  assert.equal(isoWeek(new Date("2026-10-25T00:30:00+01:00")), "2026-W43") // même nuit, après le passage à l'heure d'hiver
})

test("isoWeek handles the new year's eve boundary and week 53", () => {
  assert.equal(isoWeek(new Date("2026-01-01T00:30:00+01:00")), "2026-W01")
  assert.equal(isoWeek(new Date("2026-12-31T23:50:00+01:00")), "2026-W53")
})

test("debutDuPlan: the plan of week W starts the day after the session, its fourth day falls in W", () => {
  const jour1 = (semaine: string, depart: number) => debutDuPlan(semaine, depart).toISOString().slice(0, 10)
  // 2026-W45 : lundi 2 novembre
  assert.deepEqual(
    [1, 2, 3, 4, 5, 6, 7].map((d) => jour1("2026-W45", d)),
    ["2026-11-02", "2026-11-03", "2026-11-04", "2026-11-05", "2026-10-30", "2026-10-31", "2026-11-01"],
  )
  // 2027-W01 commence le lundi 4 janvier : une session du samedi le fait commencer dimanche 3, une du jeudi vendredi 1er
  assert.deepEqual([jour1("2027-W01", 1), jour1("2027-W01", 7), jour1("2027-W01", 5), jour1("2027-W01", 4)], ["2027-01-04", "2027-01-03", "2027-01-01", "2027-01-07"])
  // 2026-W01 commence le lundi 29 décembre 2025
  assert.deepEqual([jour1("2026-W01", 6), jour1("2026-W01", 3)], ["2025-12-27", "2025-12-31"])
  for (const semaine of ["2026-W45", "2027-W01", "2026-W53"])
    for (let d = 1; d <= 7; d++) {
      const debut = debutDuPlan(semaine, d)
      assert.equal(debut.getUTCDay() || 7, d)
      assert.equal(isoWeek(new Date(debut.getTime() + 3 * DAY + 12 * 3_600_000)), semaine)
    }
})

test("nomDuJour names plan days from the plan's first weekday; an old menu starts on Monday", () => {
  assert.deepEqual([1, 4, 7, 0].map((j) => nomDuJour({}, j)), ["lundi", "jeudi", "dimanche", "dimanche"])
  assert.deepEqual([1, 5, 6, 0].map((j) => nomDuJour({ depart: 3 }, j)), ["mercredi", "dimanche", "lundi", "mardi"])
})

test("jourDuPlan turns a weekday into a plan day: a plan from Sunday has Sunday as day 1 and Thursday as day 5", () => {
  assert.deepEqual([7, 1, 4, 6].map((j) => jourDuPlan(7, j)), [1, 2, 5, 7])
  assert.deepEqual([1, 7].map((j) => jourDuPlan(1, j)), [1, 7])
  assert.equal(nomDuJour({ depart: 7 }, jourDuPlan(7, 4)), "jeudi")
  assert.deepEqual([1, 2, 5, 7].map((j) => jourDeLaSemaine(7, j)), [7, 1, 4, 6])
})

test("jourParis is the calendar day in Paris, whatever the server's time zone", () => {
  assert.equal(jourParis(new Date("2026-12-10T23:30:00Z")), "2026-12-11")
  assert.equal(jourParis(new Date("2026-12-11T08:00:00Z")), "2026-12-11")
})

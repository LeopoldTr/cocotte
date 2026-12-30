import assert from "node:assert/strict"
import { test } from "node:test"
import { servicesDe } from "../bc/passe.ts"
import { recette } from "./fixtures.ts"
import { S, semaine } from "./semaine-tests.ts"

type W = Awaited<ReturnType<typeof semaine>>
const W46 = "/semaines/2026-W46"
const lire = async (w: W, s = W46) => (await w.req("GET", s)).body
// les dates servies par un plan
const dates = (week: any) => [...new Set<string>(week.menu.plats.flatMap(servicesDe).map((x: any) => new Date(Date.parse(week.debut_plan) + (x.r.jour - 1) * 86_400_000).toISOString().slice(0, 10)))].sort()

// deux semaines validées, cuisinées le dimanche ; mercredi, la cuisine passe à un autre jour (1 lundi … 7 dimanche)
const nouveauJour = async (jour_session: number, over = {}) => {
  const w = await semaine([14, 14])
  await lire(w)
  for (const [nom, n] of [["Plat C", 14], ["Plat D", 14]] as const) {
    const id = (await w.req("POST", "/recettes", recette(nom, "indienne", over))).body.id
    await w.req("PUT", `${W46}/recettes/${id}`, { portions: n })
  }
  assert.equal((await w.req("POST", `${W46}/plan`, {})).status, 200)
  w.mercredi()
  await w.req("PUT", "/foyer/reglages", { jour_session })
  return w
}

test("a cooking day that comes earlier: next week starts where this one ends", async () => {
  const w = await nouveauJour(4)
  const avant = await lire(w)
  assert.deepEqual([avant.foyer_change, avant.debut_plan, avant.apercu.debut_plan], [true, "2026-11-09", "2026-11-06"])
  const r = await w.req("POST", `${W46}/plan`, {})
  assert.equal(r.status, 200, JSON.stringify(r.body))
  assert.deepEqual([r.body.debut_plan, r.body.deja_prevus, r.body.jours_vides], ["2026-11-06", 3, null])
  assert.deepEqual(dates(r.body), ["2026-11-09", "2026-11-10", "2026-11-11", "2026-11-12"])
  assert.equal(dates(await lire(w, S)).at(-1), "2026-11-08")
  // seulement quatre jours à cuisiner, dimanche, la veille du premier
  assert.deepEqual([r.body.objectif, r.body.menu.premier_repas, r.body.menu.decalage], [16, undefined, -3])
  assert.equal(r.body.rapport.planning.find((d: any) => d.jour === 4).repas[0].congele, false)
  // la semaine d'après suit, sans trou ni chevauchement
  const w47 = await lire(w, "/semaines/2026-W47")
  assert.deepEqual([w47.debut_plan, w47.deja_prevus, w47.jours_vides], ["2026-11-13", 0, null])
})

test("dishes that do not freeze still feed the week that starts late, even planned at the last minute", async () => {
  const w = await nouveauJour(4, { congelable: false, frigo_jours: 3 })
  w.a_heure(new Date("2026-11-07T09:00:00Z"))
  const r = await w.req("POST", `${W46}/plan`, {})
  assert.deepEqual([r.status, r.body.menu.premier_repas, r.body.menu.en_route], [200, undefined, undefined])
  assert.deepEqual([...new Set(r.body.menu.plats.flatMap((p: any) => p.jours))].sort(), [4, 5, 6])
})

test("a cooking day that comes later: the days between the two weeks are told, until they are over", async () => {
  const w = await nouveauJour(3)
  assert.equal((await lire(w)).jours_vides, null)
  const r = await w.req("POST", `${W46}/plan`, {})
  assert.deepEqual([r.body.debut_plan, r.body.deja_prevus, r.body.jours_vides], ["2026-11-12", 0, { du: "2026-11-09", au: "2026-11-11" }])
  w.a_heure(new Date("2026-11-10T21:00:00Z"))
  assert.deepEqual((await lire(w)).jours_vides, { du: "2026-11-11", au: "2026-11-11" })
  w.a_heure(new Date("2026-11-12T09:00:00Z"))
  assert.equal((await lire(w)).jours_vides, null)
})

test("only a week first planned once under way is marked so, and stays marked", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  await w.choisir(w.a, 12)
  assert.equal((await w.valider()).en_route, undefined)
  const x = await semaine([14, 14])
  await lire(x)
  await x.req("PUT", `${W46}/recettes/${x.a}`, { portions: 6 })
  x.a_heure(new Date("2026-11-11T09:00:00Z"))
  assert.equal((await x.req("POST", `${W46}/plan`, {})).body.menu.en_route, true)
  await x.req("PUT", `${W46}/recettes/${x.a}`, { portions: 8 })
  assert.equal((await x.req("POST", `${W46}/plan`, {})).body.menu.en_route, true)
})

test("this week moves after the next one is validated: the next one asks to be redone, then fits", async () => {
  const w = await nouveauJour(7)
  const jour = (n: number) => w.req("PUT", "/foyer/reglages", { jour_session: n })
  w.a_heure(new Date("2026-11-01T08:00:00Z"))
  await jour(3)
  assert.equal((await w.req("POST", `${S}/plan`, {})).body.debut_plan, "2026-11-05")
  w.a_heure(new Date("2026-11-06T08:00:00Z"))
  await jour(7)
  assert.equal((await lire(w)).foyer_change, true)
  const r = await w.req("POST", `${W46}/plan`, {})
  assert.deepEqual([r.status, r.body.inchange, r.body.foyer_change, dates(r.body)[0]], [200, false, false, "2026-11-12"])
})

test("a week on its first day, or already being cooked, keeps its days when the cooking day changes", async () => {
  const w = await nouveauJour(7)
  // dimanche soir : la session est cochée, le lundi 9 n'est pas encore là
  w.a_heure(new Date("2026-11-08T17:00:00Z"))
  await w.req("PUT", "/foyer/reglages", { jour_session: 1 })
  assert.equal((await lire(w)).apercu.debut_plan, "2026-11-10")
  assert.equal((await w.req("PATCH", `${W46}/session/1`, { fait: true })).status, 200)
  assert.equal((await lire(w)).apercu.debut_plan, "2026-11-09")
  await w.req("PATCH", `${W46}/session/1`, { fait: false })
  // lundi matin, avant le premier repas
  w.a_heure(new Date("2026-11-09T08:00:00Z"))
  assert.equal((await w.req("POST", `${W46}/plan`, {})).body.debut_plan, "2026-11-09")
})

test("the days the week before serves are not told as someone coming back", async () => {
  const w = await nouveauJour(4)
  await w.req("POST", `${W46}/plan`, {})
  await w.req("PUT", "/foyer/reglages", { jour_session: 7 })
  const week = await lire(w)
  assert.deepEqual([week.foyer_change, week.changements], [true, []])
})

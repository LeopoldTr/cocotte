import assert from "node:assert/strict"
import { test } from "node:test"
import { servicesDe } from "../bc/passe.ts"
import type { Menu } from "../bc/types.ts"
import { rawDb, recette } from "./fixtures.ts"
import { S, semaine } from "./semaine-tests.ts"

type W = Awaited<ReturnType<typeof semaine>>
const lire = async (w: W) => (await w.req("GET", S)).body
const tardives = (week: any): string[] => week.rapport.errors.filter((e: any) => e.code === "conservation").map((e: any) => e.texte)
const joursDe = (menu: Menu, id: string) => [...new Set(menu.plats.filter((p) => p.id === id).flatMap(servicesDe).map((x) => x.r.jour))]
const soir = (jour: number) => ({ jour, moment: "soir" })
const COURT = { congelable: false, frigo_jours: 3 }

// lundi : A à midi, B le soir ; ses repas du jeudi et du vendredi viennent du congélateur
const cuisinee = async () => {
  const w = await semaine([14, 14])
  const menu = (await lire(w)).menu as Menu
  assert.ok(joursDe(menu, w.b).some((j) => j > 3))
  await w.echanger(soir(4), soir(5))
  w.mercredi()
  return w
}
const raccourcir = (w: W) => w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", COURT))

test("a dish whose recipe now keeps less long is flagged, then never served too late", async () => {
  const w = await cuisinee()
  assert.equal((await lire(w)).foyer_change, false)
  assert.equal((await raccourcir(w)).status, 200)
  const avant = await lire(w)
  assert.equal(avant.foyer_change, true)
  assert.ok(tardives(avant).length)
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, tardives(r.body), r.body.foyer_change], [200, [], false], JSON.stringify(r.body.erreurs))
  assert.deepEqual(joursDe(r.body.menu, w.b).filter((j) => j > 3), [])
  assert.deepEqual(tardives(await lire(w)), [])
})

test("two meals are not swapped when the dish no longer keeps that long", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  await raccourcir(w)
  const { menu } = await w.valider().then(() => lire(w))
  const b = menu.plats.find((p: any) => p.id === w.b)
  const k = b.jours.lastIndexOf(3)
  const r = await w.req("PATCH", `${S}/plan`, { a: { jour: 3, moment: b.repas[k] }, b: soir(6) })
  assert.equal(r.status, 400, JSON.stringify(r.body.menu?.plats))
})

test("a catalogue recipe edited at home stays the dish already cooked", async () => {
  const w = await cuisinee()
  await rawDb.query("update recettes set foyer_id = null where id = $1", [w.b])
  await rawDb.query("insert into catalogue_meta (recette_id, statut) values ($1, 'verifiee')", [w.b])
  await w.req("PATCH", `${S}/session/${(await lire(w)).menu.session.findIndex((e: any) => e.pour.includes(w.b)) + 1}`, { fait: true })
  const copie = (await raccourcir(w)).body.id
  assert.notEqual(copie, w.b)
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, tardives(r.body)], [200, []], JSON.stringify(r.body.erreurs))
  assert.deepEqual(joursDe(r.body.menu, copie).filter((j) => j > 3), [])
  assert.ok(r.body.menu.session.some((e: any) => e.fait && e.pour.includes(copie)))
  assert.ok(!r.body.menu.plats.some((p: any) => p.id === w.b))
})

test("a dish already started keeps its cooking day", async () => {
  const w = await semaine([14, 14])
  w.a_heure(new Date("2026-11-02T07:00:00Z"))
  await w.req("PATCH", `${S}/session/${(await lire(w)).menu.session.findIndex((e: any) => e.pour.includes(w.b)) + 1}`, { fait: true })
  assert.equal((await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 14, jour: 5 })).status, 409)
})

const etapeDe = (week: any, id: string) => week.menu.session.findIndex((e: any) => e.pour.includes(id)) + 1
const cocher = async (w: W, id: string, fait = true) => w.req("PATCH", `${S}/session/${etapeDe(await lire(w), id)}`, { fait })
const reglages = (w: W, jour_session: number) => w.req("PUT", "/foyer/reglages", { jour_session })

test("a plan that runs into the next calendar week still follows its catalogue recipe", async () => {
  const w = await semaine([14, 14])
  await reglages(w, 3)
  await w.valider()
  await rawDb.query("update recettes set foyer_id = null where id = $1", [w.b])
  await rawDb.query("insert into catalogue_meta (recette_id, statut) values ($1, 'verifiee')", [w.b])
  w.a_heure(new Date("2026-11-09T08:00:00Z"))
  assert.equal((await w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", { congelable: false, frigo_jours: 1 }))).status, 200)
  assert.equal((await lire(w)).foyer_change, true)
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, r.body.inchange, tardives(r.body)], [200, false, []], JSON.stringify(r.body.erreurs))
})

test("a dish cooked before its day counts from the day it was cooked", async () => {
  const w = await semaine([14, 14], COURT)
  w.a_heure(new Date("2026-11-01T17:00:00Z"))
  await reglages(w, 2)
  await w.valider()
  await cocher(w, w.b)
  await reglages(w, 7)
  await w.valider()
  await w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", { congelable: false, frigo_jours: 2 }))
  // cuisiné dimanche : mercredi, c'est trop tard
  assert.ok(tardives(await lire(w)).some((t) => t.includes("mercredi")))
  assert.deepEqual(joursDe(await w.valider(), w.b).filter((j) => j > 2), [])
})

test("the cooking day moved once everything is cooked: the plan still validates", async () => {
  const w = await semaine([14, 14], COURT)
  w.a_heure(new Date("2026-11-02T08:00:00Z"))
  await cocher(w, w.a)
  await cocher(w, w.b)
  await reglages(w, 2)
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, tardives(r.body)], [200, []], JSON.stringify(r.body.erreurs))
})

test("a very old plan, without portions nor eaters, does not make a cooked dish younger", async () => {
  const w = await semaine([14, 14])
  await rawDb.query(
    "update semaines set menu = (menu - 'empreinte' - 'signature' - 'non_couverts') || jsonb_build_object('plats', (select jsonb_agg(p - 'parts' - 'mangeurs') from jsonb_array_elements(menu->'plats') p)) where menu->'plats' @> $1::text::jsonb",
    [JSON.stringify([{ id: w.b }])],
  )
  w.mercredi()
  await raccourcir(w)
  const menu = await w.valider()
  assert.deepEqual([menu.plats.find((p: any) => p.id === w.b).cuit, joursDe(menu, w.b).filter((j) => j > 3)], [0, []])
})

test("a meal filled from its day moves when its dish no longer keeps until then", async () => {
  const w = await semaine([14, 10])
  const c = (await w.req("POST", "/recettes", recette("Plat C", "indienne"))).body.id
  const vide = (await lire(w)).menu.non_couverts.at(-1)
  assert.equal((await w.req("POST", `${S}/plan/repas/${vide.jour}/${vide.moment}`, { par: c })).status, 200)
  await w.req("PUT", `/recettes/${c}`, recette("Plat C", "indienne", COURT))
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, tardives(r.body)], [200, []], JSON.stringify(r.body.erreurs))
})

test("a dish taken off then put back is as old as when it was cooked", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  await raccourcir(w)
  const c = (await w.req("POST", "/recettes", recette("Plat C", "indienne"))).body.id
  assert.equal((await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: c })).status, 200)
  await w.choisir(c, 6)
  await w.valider()
  const r = await w.req("PUT", `${S}/plan/plats/${c}`, { par: w.b })
  // cuisiné dimanche, il ne tient que jusqu'à mercredi : il ne prend pas des repas plus tard
  assert.equal(r.status, 400, JSON.stringify(r.body.menu?.plats))
})

test("taken off then chosen again before its first meal, its label still says when it was cooked", async () => {
  const w = await semaine([14, 14])
  const etiquette = async () => (await lire(w)).etiquettes.find((e: any) => e.plat === w.b)?.limite
  const avant = await etiquette()
  w.a_heure(new Date("2026-11-02T15:00:00Z"))
  await w.choisir(w.b, 0)
  await w.valider()
  await w.choisir(w.b, 14)
  const menu = await w.valider()
  const b = menu.plats.find((p: any) => p.id === w.b)
  assert.deepEqual([b.cuit, b.remis, menu.partis], [0, true, undefined])
  assert.ok([avant, null].includes(await etiquette()))
})

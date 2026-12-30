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

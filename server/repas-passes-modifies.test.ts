// Changer le jour de cuisine, remplacer, supprimer, remplir ou échanger : un repas passé ne bouge jamais, même sans étape cochée.
import { test } from "node:test"
import assert from "node:assert/strict"
import { recette } from "./fixtures.ts"
import { MARDI_SOIR, NOIX, passes, S, SANS_VIANDE, semaine, services, servies } from "./semaine-tests.ts"

const plat = (menu: any, id: string) => menu.plats.find((p: any) => p.id === id)
type Monde = Awaited<ReturnType<typeof semaine>>
const nouveau = async (w: Monde, nom: string, over = {}) => (await w.req("POST", "/recettes", recette(nom, "indienne", over))).body.id as string
const lire = async (w: Monde) => (await w.req("GET", S)).body

test("replacing a dish mid-week leaves its eaten meals, and gives the new one only what was left", async () => {
  const w = await semaine([14, 14])
  const avant = (await lire(w)).menu
  w.mercredi()
  const c = await nouveau(w, "Plat C")
  const r = await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: c })
  assert.equal(r.status, 200, JSON.stringify(r.body))
  assert.deepEqual(passes(r.body.menu), passes(avant))
  assert.deepEqual([servies(r.body.menu, w.b), servies(r.body.menu, c)], [[4, 4], [10, 10]])
  assert.deepEqual(r.body.propositions.map((p: any) => [p.recette.id, p.portions]).filter(([id]: string[]) => id !== w.a), [[w.b, 0], [c, 10]])
  // rien à cuisiner pour le plat parti ; revalider ne change rien au passé
  assert.ok(r.body.menu.session.every((e: any) => !e.pour.includes(w.b)))
  await w.choisir(w.a, 12)
  assert.deepEqual(passes(await w.valider()), passes(avant))
})

test("deleting a dish mid-week empties only its meals to come", async () => {
  const w = await semaine([14, 14])
  const avant = (await lire(w)).menu
  w.mercredi()
  const r = await w.req("DELETE", `${S}/plan/plats/${w.b}`)
  assert.equal(r.status, 200, JSON.stringify(r.body))
  assert.deepEqual(passes(r.body.menu), passes(avant))
  assert.ok(r.body.menu.non_couverts.length === 5 && r.body.menu.non_couverts.every((n: any) => n.jour >= 3))
})

test("a past meal is not swapped", async () => {
  const w = await semaine([14, 14])
  const avant = (await lire(w)).menu
  w.mercredi()
  const r = await w.req("PATCH", `${S}/plan`, { a: MARDI_SOIR, b: { jour: 3, moment: "midi" } })
  assert.deepEqual([r.status, r.body.erreurs], [400, ["mardi soir est passé : ce repas ne change plus"]])
  assert.deepEqual((await lire(w)).menu.plats, avant.plats)
})

test("a new cooking day mid-week keeps the eaten meals and the plan's own days", async () => {
  const w = await semaine([14, 14])
  const avant = (await lire(w)).menu
  w.mercredi()
  await w.req("PUT", "/foyer/reglages", { jour_session: 3 })
  const vue = await lire(w)
  assert.deepEqual([vue.foyer_change, vue.apercu.depart, vue.apercu.debut_plan], [true, 1, "2026-11-02"])
  const apres = await w.valider()
  assert.deepEqual([passes(apres), apres.depart ?? 1], [passes(avant), 1])
  assert.equal((await lire(w)).foyer_change, false)
  // la semaine d'après suit le nouveau jour
  await w.req("GET", "/semaines/2026-W46")
  assert.equal((await w.req("GET", "/semaines/2026-W46")).body.depart, 4)
})

test("a dish eaten then taken off can fill an empty meal again, cooked anew", async () => {
  const w = await semaine([10, 4])
  const avant = (await lire(w)).menu
  w.mercredi()
  await w.choisir(w.b, 0)
  const sans = await w.valider()
  const vide = sans.non_couverts.at(-1)
  const r = await w.req("POST", `${S}/plan/repas/${vide.jour}/${vide.moment}`, { par: w.b })
  assert.equal(r.status, 200, JSON.stringify(r.body))
  assert.deepEqual(passes(r.body.menu), passes(avant))
  assert.deepEqual([plat(r.body.menu, w.b).jours, plat(r.body.menu, w.b).retire], [[vide.jour], undefined])
  assert.deepEqual(r.body.menu.session.filter((e: any) => e.pour.includes(w.b)).map((e: any) => e.fait), plat(r.body.menu, w.b) && recette("Plat B", "turque").etapes.map(() => false))
  assert.equal(new Set(r.body.menu.plats.map((p: any) => p.id)).size, r.body.menu.plats.length)
  await w.choisir(w.a, 12)
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
  assert.deepEqual(plat(apres, w.b).jours, [vide.jour])
})

test("the cooking evening of a dish already eaten is refused, not ignored", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  const r = await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 14, jour: 5 })
  assert.deepEqual([r.status, r.body.erreurs], [409, ["Plat B a déjà été mangé : son jour de cuisine ne change plus"]])
  assert.equal((await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 12, jour: null })).status, 200)
})

test("validating again never leaves a dish the current diet forbids, even after a change and back", async () => {
  const w = await semaine([14, 6], SANS_VIANDE)
  const vegetarien = (regime: string) => w.req("PUT", `/membres/${w.sam}`, { profil: { regime } })
  await w.choisir(w.a, 7)
  await vegetarien("vegetarien")
  const sans = await w.valider()
  const vide = sans.non_couverts.find((n: any) => n.jour > 2 && n.mangeurs.includes(w.sam))
  w.mercredi()
  await vegetarien("omnivore")
  const d = await nouveau(w, "Plat D")
  assert.equal((await w.req("POST", `${S}/plan/repas/${vide.jour}/${vide.moment}`, { par: d })).status, 200)
  await vegetarien("vegetarien")
  assert.equal((await lire(w)).foyer_change, true)
  const r = await w.req("POST", `${S}/plan`, {})
  assert.deepEqual([r.status, r.body.inchange], [200, false], JSON.stringify(r.body))
  const interdits = services(r.body.menu, (j) => j >= 3).filter((x: string) => /Plat [AD]/.test(x) && x.includes(w.sam))
  assert.deepEqual(interdits, [])
  assert.equal((await w.req("POST", `${S}/plan`, {})).body.inchange, true)
})

test("the past holds when the new dish is one already taken off, and when someone is allergic", async () => {
  const w = await semaine([14, 14], NOIX)
  const avant = (await lire(w)).menu
  w.mercredi()
  await w.choisir(w.b, 0)
  await w.valider()
  const r = await w.req("PUT", `${S}/plan/plats/${w.a}`, { par: w.b })
  assert.equal(r.status, 200, JSON.stringify(r.body))
  assert.deepEqual(passes(r.body.menu), passes(avant))
  await w.arrive("Zoé", { allergenes: ["fruits_a_coque"] })
  assert.equal((await w.req("POST", `${S}/plan`, {})).status, 409)
})

test("a recipe edited so it keeps less long does not wipe the meals already eaten", async () => {
  const w = await semaine([14, 8], { congelable: false, frigo_jours: 3 })
  await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 8, jour: 1 })
  const avant = await w.valider()
  w.a_heure(new Date("2026-11-05T08:00:00Z"))
  assert.equal((await w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", { congelable: false, frigo_jours: 1 }))).status, 200)
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
})

test("once a dish with an allergen is taken off, the week validates again", async () => {
  const w = await semaine([14, 14], SANS_VIANDE)
  const allergique = (allergenes: string[]) => w.req("PUT", `/membres/${w.sam}`, { profil: { allergenes } })
  await allergique(["fruits_a_coque"])
  await w.valider()
  await allergique([])
  const d = await nouveau(w, "Plat D", NOIX)
  assert.equal((await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: d })).status, 200)
  w.mercredi()
  await allergique(["fruits_a_coque"])
  assert.equal((await w.req("POST", `${S}/plan`, {})).status, 409)
  assert.equal((await w.req("DELETE", `${S}/plan/plats/${d}`)).status, 200)
  await w.valider()
  assert.equal((await w.req("POST", `${S}/plan`, {})).body.inchange, true)
})

test("someone allergic only makes the week forget the dishes with that allergen, not the healthy ones eaten too", async () => {
  const w = await semaine([4, 4], NOIX)
  const [c, d, e] = [await nouveau(w, "Plat C", NOIX), await nouveau(w, "Plat D", SANS_VIANDE), await nouveau(w, "Plat E", SANS_VIANDE)]
  await w.choisir(w.a, 0)
  for (const [id, n] of [[c, 4], [d, 4], [e, 12]] as const) await w.choisir(id, n)
  const avant = await w.valider()
  w.a_heure(new Date("2026-11-06T08:00:00Z"))
  for (const id of [w.b, c, d]) await w.choisir(id, 0)
  await w.valider()
  await w.arrive("Zoé", { allergenes: ["fruits_a_coque"] })
  const apres = await w.valider()
  const deD = (m: any) => services(m, (j) => j < 5).filter((x: string) => x.includes("Plat D"))
  assert.ok(deD(avant).length > 0)
  assert.deepEqual(deD(apres), deD(avant))
  assert.ok(!apres.plats.some((p: any) => p.id === w.b || p.id === c))
})

test("when the only dish eaten has the newcomer's allergen, taking it off is enough to validate", async () => {
  const w = await semaine([14, 2], NOIX)
  await w.choisir(w.a, 0)
  await w.choisir(w.b, 14)
  const d = await nouveau(w, "Plat D", SANS_VIANDE)
  await w.valider()
  w.a_heure(new Date("2026-11-02T14:00:00Z"))
  await w.arrive("Zoé", { allergenes: ["fruits_a_coque"] })
  assert.equal((await w.req("POST", `${S}/plan`, {})).status, 409)
  await w.choisir(w.b, 0)
  await w.choisir(d, 14)
  const apres = await w.valider()
  assert.ok(!apres.plats.some((p: any) => p.id === w.b))
})

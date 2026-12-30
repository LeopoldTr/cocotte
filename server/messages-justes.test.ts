import assert from "node:assert/strict"
import { test } from "node:test"
import { recette } from "./fixtures.ts"
import { S, semaine } from "./semaine-tests.ts"

type W = Awaited<ReturnType<typeof semaine>>
const lire = async (w: W) => (await w.req("GET", S)).body
const siennes = (menu: any, id: string) => menu.session.map((e: any, i: number) => ({ ...e, n: i + 1 })).filter((e: any) => e.pour.includes(id))
const LUNDI = new Date("2026-11-02T07:00:00Z")

test("a cooked dish taken off then put back keeps its steps done, and who did them", async () => {
  const w = await semaine([14, 14])
  w.a_heure(LUNDI)
  const [premiere] = siennes((await lire(w)).menu, w.b)
  await w.req("PATCH", `${S}/session/${premiere.n}`, { fait: true })
  const vue = await lire(w)
  assert.ok(vue.cuisines.includes(w.b))
  const faite = siennes(vue.menu, w.b)[0]
  await w.choisir(w.b, 0)
  assert.ok(!siennes(await w.valider(), w.b).length)
  // une autre validation entre-temps ne les oublie pas
  await w.choisir(w.a, 12)
  await w.valider()
  await w.choisir(w.b, 14)
  const menu = await w.valider()
  const [remise, ...reste] = siennes(menu, w.b)
  assert.deepEqual([remise.fait, remise.par, remise.le], [true, faite.par, faite.le])
  assert.ok(reste.every((e: any) => !e.fait))
  assert.equal(menu.etapes_parties, undefined)
})

test("a dish put back to be cooked again another evening starts from its first step", async () => {
  const w = await semaine([14, 14])
  w.a_heure(LUNDI)
  await w.req("PATCH", `${S}/session/${siennes((await lire(w)).menu, w.b)[0].n}`, { fait: true })
  await w.choisir(w.b, 0)
  await w.valider()
  await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 6, jour: 5 })
  assert.ok(siennes(await w.valider(), w.b).every((e: any) => !e.fait))
})

test("nothing is cooked before its session", async () => {
  const w = await semaine([14, 14])
  assert.deepEqual((await lire(w)).cuisines, [])
})

const DINDE = "filet de dinde"
const dinde = { ingredients: [{ nom: DINDE, qte: 400, unite: "g" }, { nom: "Tomates", qte: 100, unite: "g" }] }

test("an article bought in part says what is missing and its price, not the whole", async () => {
  const w = await semaine([8, 8], dinde)
  const ligne = (week: any) => week.rapport.courses.find((x: any) => x.nom === DINDE)
  const coche = (week: any) => week.cochees.find((x: any) => x.nom === DINDE)
  const avant = ligne(await lire(w))
  await w.req("PUT", `${S}/courses/${encodeURIComponent(DINDE)}`, { coche: true, achat: avant.achat })
  assert.equal(coche(await lire(w)).manque, undefined)
  await w.choisir(w.b, 20)
  await w.valider()
  const apres = await lire(w)
  const c = coche(apres)
  const g = (x: string) => Number(/^\d+/.exec(x)?.[0])
  assert.equal(c.a_jour, false)
  assert.equal(g(c.manque), g(ligne(apres).achat) - g(avant.achat), `${avant.achat} / ${ligne(apres).achat} / ${c.manque}`)
  assert.ok(Math.abs(c.manque_cout - (ligne(apres).cout - avant.cout)) < 0.02)
})

test("a dish that can't be frozen is never to take out of the freezer", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  await w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", { congelable: false, frigo_jours: 3 }))
  const week = await lire(w)
  assert.ok(week.rapport.errors.some((e: any) => e.code === "conservation"))
  assert.deepEqual(week.rapport.planning.flatMap((j: any) => j.repas).filter((r: any) => r.id === w.b && r.congele), [])
  assert.equal(week.etiquettes.find((e: any) => e.plat === w.b).congelateur, null)
})

test("the shopping day is never before the day the week was planned", async () => {
  const w = await semaine([14, 14])
  await w.req("PUT", "/foyer/reglages", { jour_courses: 6 })
  assert.deepEqual([(await lire(w)).date_courses, (await lire(w)).courses_prevues], ["2026-10-31", "2026-10-31"])
  // la semaine d'après, validée le lundi où elle commence : son samedi est passé
  const S46 = "/semaines/2026-W46"
  w.a_heure(new Date("2026-11-09T08:00:00Z"))
  await w.req("GET", S46)
  const c = (await w.req("POST", "/recettes", recette("Plat C", "indienne"))).body.id
  await w.req("PUT", `${S46}/recettes/${c}`, { portions: 8 })
  const r = await w.req("POST", `${S46}/plan`, {})
  assert.deepEqual([r.status, r.body.date_courses, r.body.courses_prevues], [200, "2026-11-09", "2026-11-09"], JSON.stringify(r.body.erreurs))
  w.a_heure(new Date("2026-11-11T08:00:00Z"))
  assert.equal((await w.req("GET", S46)).body.date_courses, "2026-11-09")
  // un plat commencé puis la semaine refaite : rien n'est « cuisiné avant ces courses »
  const { menu } = (await w.req("GET", S46)).body
  await w.req("PATCH", `${S46}/session/${siennes(menu, c)[0].n}`, { fait: true })
  await w.req("PUT", `${S46}/recettes/${w.a}`, { portions: 6 })
  const refaite = (await w.req("POST", `${S46}/plan`, {})).body
  assert.ok(refaite.rapport.courses.length)
  assert.deepEqual(refaite.rapport.courses.filter((x: any) => x.cuisson_avant_courses), [])
})

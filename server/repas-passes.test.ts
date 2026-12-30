// Un repas passé ne change plus, ni de plat ni de mangeurs, et ses portions ne se resservent pas.
import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { AVANT, newFoyer, PROFIL, rawDb, recette } from "./fixtures.ts"

const S = "/semaines/2026-W45"
const TOUT = Array(14).fill("maison")
const data = loadData(new URL("..", import.meta.url))
// mercredi 4 novembre, 9 h à Paris : lundi et mardi sont passés
const MERCREDI = new Date("2026-11-04T08:00:00Z")
const [LUNDI_MIDI, LUNDI_SOIR, MARDI_SOIR] = [{ jour: 1, moment: "midi" }, { jour: 1, moment: "soir" }, { jour: 2, moment: "soir" }]

const NOIX = { ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }, { nom: "noix", qte: 100, unite: "g" }] }

const SANS_VIANDE = { ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }, { nom: "Tomates", qte: 800, unite: "g" }] }

// deux personnes à tous les repas, deux plats a et b
async function semaine(portions: [number, number], over = {}) {
  let maintenant = AVANT()
  const app = createApp({ now: () => maintenant, db: rawDb, data })
  const a_heure = (d: Date) => {
    maintenant = d
  }
  const f = await newFoyer()
  const req = async (method: string, path: string, body?: unknown) => {
    const r = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${f.jeton}` }, body: body === undefined ? undefined : JSON.stringify(body) })
    return { status: r.status, body: r.status === 204 ? null : await r.json() }
  }
  await req("PUT", `/membres/${f.membre.id}`, { profil: { repas: TOUT } })
  const arrive = async (nom: string, profil = {}) => (await req("POST", "/membres", { nom, profil: { ...PROFIL, repas: TOUT, ...profil } })).body.id as string
  const sam = await arrive("Sam")
  const a = (await req("POST", "/recettes", recette("Plat A", "levantine"))).body.id as string
  const b = (await req("POST", "/recettes", recette("Plat B", "turque", over))).body.id as string
  const choisir = (id: string, n: number) => req("PUT", `${S}/recettes/${id}`, { portions: n })
  await choisir(a, portions[0])
  await choisir(b, portions[1])
  const valider = async () => {
    const r = await req("POST", `${S}/plan`, {})
    assert.equal(r.status, 200, JSON.stringify(r.body))
    return r.body.menu
  }
  await valider()
  const echanger = async (x: object, y: object) => (await req("PATCH", `${S}/plan`, { a: x, b: y })).body.menu
  return { req, sam, a, b, arrive, choisir, valider, echanger, a_heure, mercredi: () => a_heure(MERCREDI) }
}

// chaque service du plan : jour, moment, plat, mangeurs
const services = (menu: any, garde: (jour: number) => boolean) =>
  menu.plats.flatMap((p: any) => p.jours.flatMap((j: number, k: number) => (garde(j) ? [`${j} ${p.repas[k]} ${p.nom} ${p.parts[k]} ${[...p.mangeurs[k]].sort().join("+")}`] : []))).sort()
const passes = (menu: any) => services(menu, (j) => j < 3)
const servies = (menu: any, id: string) => {
  const p = menu.plats.find((x: any) => x.id === id)
  return [p.parts.reduce((n: number, x: number) => n + x, 0), p.portions]
}

test("a past meal does not give its dish to a later one when the portions change", async () => {
  const w = await semaine([14, 14])
  await w.echanger({ jour: 5, moment: "soir" }, { jour: 6, moment: "midi" })
  const avant = await w.echanger(LUNDI_MIDI, LUNDI_SOIR)
  w.mercredi()
  await w.choisir(w.a, 2)
  await w.choisir(w.b, 26)
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
  // le plat a, choisi pour 2 mais déjà mangé 4 fois, ne revient pas
  assert.deepEqual(servies(apres, w.a), [4, 4])
  assert.ok(apres.echanges.some((r: any) => r.jour === 1 && r.moment === "midi"))
})

const DEPARTS: Record<string, (w: Awaited<ReturnType<typeof semaine>>) => Promise<unknown>> = {
  "eats less": (w) => w.req("PUT", `/membres/${w.sam}`, { profil: { part: 0.5 } }),
  "was away on Monday": (w) => w.req("PUT", `/membres/${w.sam}`, { profil: { repas: [null, null, ...TOUT.slice(2)] } }),
  leaves: (w) => w.req("DELETE", `/membres/${w.sam}`),
}
for (const [quoi, change] of Object.entries(DEPARTS))
  test(`past meals keep their dish and eaters when one of them ${quoi}`, async () => {
    const w = await semaine([12, 12])
    const avant = await w.echanger(LUNDI_MIDI, MARDI_SOIR)
    w.mercredi()
    await change(w)
    const apres = await w.valider()
    assert.deepEqual(passes(apres), passes(avant))
    assert.ok([w.a, w.b].every((id) => servies(apres, id)[0] <= 12))
  })

test("ordinary past meals stay too, and what was eaten is not served again to someone arriving", async () => {
  const w = await semaine([12, 12])
  const avant = (await w.req("GET", S)).body.menu
  w.mercredi()
  await w.arrive("Zoé")
  const apercu = (await w.req("GET", S)).body.apercu.couverts.manquants
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
  for (const id of [w.a, w.b]) assert.ok(servies(apres, id)[0] <= 12)
  assert.deepEqual(apercu.map((x: any) => [x.jour, x.moment]), apres.non_couverts.map((x: any) => [x.jour, x.moment]))
  // relu tel quel, et revalidé sans changement
  assert.deepEqual(passes((await w.req("GET", S)).body.menu), passes(avant))
  assert.equal((await w.req("POST", `${S}/plan`, {})).body.inchange, true)
})

test("a dish taken off the week keeps the meals already eaten, with its ticked steps, and nothing more", async () => {
  const w = await semaine([14, 14])
  const avant = (await w.req("GET", S)).body.menu
  for (const n of avant.session.keys()) await w.req("PATCH", `${S}/session/${n + 1}`, { fait: true })
  w.mercredi()
  await w.choisir(w.b, 0)
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
  assert.deepEqual(servies(apres, w.b), [4, 4])
  assert.ok(apres.session.every((e: any) => e.fait) && apres.session.length === avant.session.length)
})

test("a dish eaten on Monday then taken off for someone allergic does not block the week", async () => {
  const w = await semaine([14, 14], NOIX)
  w.mercredi()
  await w.arrive("Zoé", { allergenes: ["fruits_a_coque"] })
  assert.equal((await w.req("POST", `${S}/plan`, {})).status, 409)
  await w.choisir(w.b, 0)
  assert.ok((await w.valider()).plats.every((p: any) => p.id !== w.b))
})

test("someone who turns vegetarian mid-week keeps the meat already eaten, and gets none from then on", async () => {
  const w = await semaine([4, 14], SANS_VIANDE)
  const avant = (await w.req("GET", S)).body.menu
  w.mercredi()
  await w.req("PUT", `/membres/${w.sam}`, { profil: { regime: "vegetarien" } })
  assert.deepEqual((await w.req("GET", S)).body.apercu.erreurs, [])
  const apres = await w.valider()
  assert.deepEqual(passes(apres), passes(avant))
  assert.ok(servies(apres, w.a)[0] <= 4 && servies(apres, w.b)[0] <= 14)
  assert.ok(!services(apres, (j) => j >= 3).some((x: string) => x.includes("Plat A") && x.includes(w.sam)))
})

test("a vegetarian whose only dish is taken off mid-week still blocks the week, even if some was eaten", async () => {
  const w = await semaine([14, 14], SANS_VIANDE)
  await w.req("PUT", `/membres/${w.sam}`, { profil: { regime: "vegetarien" } })
  await w.valider()
  w.mercredi()
  await w.choisir(w.b, 0)
  const refus = await w.req("POST", `${S}/plan`, {})
  assert.equal(refus.status, 409)
  assert.match(refus.body.erreurs[0], /rien pour Sam/)
})

test("a dish taken off the week, already eaten, can no longer be replaced, deleted nor swapped", async () => {
  const w = await semaine([14, 14])
  w.mercredi()
  await w.choisir(w.b, 0)
  const avant = await w.valider()
  const c = (await w.req("POST", "/recettes", recette("Plat C", "indienne"))).body.id
  assert.equal((await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: c })).status, 409)
  assert.equal((await w.req("DELETE", `${S}/plan/plats/${w.b}`)).status, 409)
  const mange = avant.plats.find((p: any) => p.id === w.b)
  const echange = await w.req("PATCH", `${S}/plan`, { a: { jour: mange.jours[0], moment: mange.repas[0] }, b: { jour: 4, moment: "soir" } })
  assert.deepEqual([echange.status, echange.body.erreurs], [400, ["Plat B a déjà été mangé : ce repas ne change plus"]])
  assert.deepEqual((await w.req("GET", S)).body.menu.plats, avant.plats)
})

test("only the dish someone is allergic to leaves the past, not the other dishes taken off", async () => {
  const w = await semaine([14, 14], NOIX)
  const avant = (await w.req("GET", S)).body.menu
  w.mercredi()
  const c = (await w.req("POST", "/recettes", recette("Plat C", "indienne"))).body.id
  await w.choisir(c, 14)
  await w.choisir(w.a, 0)
  await w.choisir(w.b, 0)
  await w.arrive("Zoé", { allergenes: ["fruits_a_coque"] })
  const de = (x: string) => x.includes("Plat A")
  assert.deepEqual(passes(await w.valider()).filter(de), passes(avant).filter(de))
})

test("today's lunch is past from 2 pm on, not before", async () => {
  for (const [heure, fige] of [["12:59", false], ["13:00", true]] as const) {
    const w = await semaine([14, 14])
    const avant = (await w.req("GET", S)).body.menu
    const midi = (m: any) => services(m, (j) => j === 1).filter((x: string) => x.includes("midi"))
    w.a_heure(new Date(`2026-11-02T${heure}:00Z`))
    await w.arrive("Zoé")
    const apres = await w.valider()
    assert.equal(JSON.stringify(midi(apres)) === JSON.stringify(midi(avant)), fige, heure)
  }
})

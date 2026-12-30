import assert from "node:assert/strict"
import { test } from "node:test"
import { recette } from "./fixtures.ts"
import { S, semaine } from "./semaine-tests.ts"

type W = Awaited<ReturnType<typeof semaine>>
// de la dinde au gramme près : 100 g par portion pour dinde(4)
const dinde = (qte: number) => ({ ingredients: [{ nom: "filet de dinde", qte: 100 * qte, unite: "g" }, { nom: "Tomates", qte: 100, unite: "g" }] })
const DINDE = "filet de dinde"
const lire = async (w: W) => (await w.req("GET", S)).body
const ligne = (week: any, nom = DINDE) => week.rapport.courses.find((x: any) => x.nom === nom)
const coche = (week: any, nom = DINDE) => week.cochees.find((x: any) => x.nom === nom)
const acheter = async (w: W, nom = DINDE) => w.req("PUT", `${S}/courses/${encodeURIComponent(nom)}`, { coche: true, achat: ligne(await lire(w), nom).achat })
const grammes = (week: any) => Number(/^([\d,]+) g/.exec(ligne(week).besoin)?.[1])
const nouveau = async (w: W, nom: string, over = {}) => (await w.req("POST", "/recettes", recette(nom, "indienne", over))).body.id as string

test("replacing a cooked dish puts the ingredient they share back on the list", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = grammes(await lire(w))
  w.mercredi()
  assert.equal(coche(await lire(w)).a_jour, true)
  const c = await nouveau(w, "Plat C", dinde(4))
  const vue = (await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: c })).body
  // B a pris 100 g par portion pour ses 14 portions ; C en demande 10 de plus
  assert.equal(grammes(vue), avant + 1000)
  assert.equal(coche(vue).a_jour, false)
  // racheté, l'article l'est pour de bon ; revalider ne redemande rien
  await acheter(w)
  assert.equal(coche(await lire(w)).a_jour, true)
  await w.choisir(w.a, 12)
  await w.valider()
  assert.equal(coche(await lire(w)).a_jour, true)
})

test("the same through a new validation, and the dish put back asks for nothing more", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = grammes(await lire(w))
  w.mercredi()
  const c = await nouveau(w, "Plat C", dinde(4))
  await w.choisir(w.b, 0)
  await w.choisir(c, 10)
  const apercu = (await lire(w)).apercu
  await w.valider()
  const vue = await lire(w)
  assert.deepEqual([grammes(vue), coche(vue).a_jour], [avant + 1000, false])
  assert.equal(apercu.cout, vue.apercu.cout)
  await w.choisir(c, 0)
  await w.choisir(w.b, 14)
  await w.valider()
  assert.deepEqual([grammes(await lire(w)), coche(await lire(w)).a_jour], [avant, true])
})

test("before anything is cooked, or when the article was never ticked, only what is needed counts", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = grammes(await lire(w))
  const c = await nouveau(w, "Plat C", dinde(4))
  const vue = (await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: c })).body
  assert.deepEqual([grammes(vue), coche(vue).a_jour], [avant, true])
  const x = await semaine([14, 14], dinde(4))
  x.mercredi()
  const d = await nouveau(x, "Plat D", dinde(4))
  const jamais = (await x.req("PUT", `${S}/plan/plats/${x.b}`, { par: d })).body
  assert.equal(grammes(jamais), avant)
  await acheter(x)
  assert.equal(coche(await lire(x)).a_jour, true)
})

test("an article unticked was not bought: no dish used it", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = grammes(await lire(w))
  w.mercredi()
  await w.req("PUT", `${S}/plan/plats/${w.b}`, { par: await nouveau(w, "Plat C", dinde(4)) })
  await w.req("PUT", `${S}/courses/${encodeURIComponent(DINDE)}`, { coche: false })
  assert.equal(grammes(await lire(w)), avant)
  await acheter(w)
  assert.equal(coche(await lire(w)).a_jour, true)
})

const total = async (w: W) => grammes(await lire(w))
const remplacer = (w: W, id: string, par: string) => w.req("PUT", `${S}/plan/plats/${id}`, { par })

test("changing one's mind buys nothing twice: a replacement replaced, or undone", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = await total(w)
  w.mercredi()
  const [c, d] = [await nouveau(w, "Plat C", dinde(4)), await nouveau(w, "Plat D", dinde(4))]
  await remplacer(w, w.b, c)
  await remplacer(w, c, d)
  assert.equal(await total(w), avant + 1000)
  await remplacer(w, d, w.b)
  assert.equal(await total(w), avant)
  await w.choisir(w.a, 12)
  await w.valider()
  assert.ok((await total(w)) <= avant)
  // rempli pour un autre jour, il se cuisine à nouveau : la dinde se rachète
  await w.req("DELETE", `${S}/plan/plats/${w.b}`)
  const vide = (await lire(w)).menu.non_couverts.at(-1)
  const sans = await total(w)
  await w.req("POST", `${S}/plan/repas/${vide.jour}/${vide.moment}`, { par: w.b })
  assert.equal(await total(w), sans + 200)
})

test("cooked on sunday, nothing ticked nor eaten yet: what was cooked is used up, and taking the dish back asks for nothing", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = await total(w)
  w.a_heure(new Date("2026-11-02T07:00:00Z"))
  await w.choisir(w.b, 0)
  await w.valider()
  await w.choisir(w.b, 14)
  await w.valider()
  assert.equal(await total(w), avant)
  await remplacer(w, w.b, await nouveau(w, "Plat C", dinde(4)))
  assert.equal(await total(w), avant + 1400)
})

test("a dish put back to be cooked another evening is bought again", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = await total(w)
  w.a_heure(new Date("2026-11-02T07:00:00Z"))
  await w.choisir(w.b, 0)
  await w.valider()
  await w.req("PUT", `${S}/recettes/${w.b}`, { portions: 10, jour: 3 })
  await w.valider()
  assert.equal(await total(w), avant + 1000)
  await w.choisir(w.a, 12)
  await w.valider()
  assert.equal(await total(w), avant + 1000)
})

test("a step ticked by mistake then unticked leaves nothing on the list", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = await total(w)
  const n = (await lire(w)).menu.session.findIndex((e: any) => e.pour.includes(w.b)) + 1
  const c = await nouveau(w, "Plat C", dinde(4))
  await w.req("PATCH", `${S}/session/${n}`, { fait: true })
  await w.choisir(w.b, 10)
  await w.choisir(c, 4)
  await w.valider()
  assert.equal(await total(w), avant + 400)
  await w.req("PATCH", `${S}/session/${n}`, { fait: false })
  assert.equal(await total(w), avant)
})

test("the same article written in another unit is not counted twice", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w, "tomate")
  const tomates = async () => Number(/^([\d,]+) g/.exec(ligne(await lire(w), "tomate").besoin)![1])
  w.mercredi()
  await w.req("PUT", `/recettes/${w.b}`, recette("Plat B", "turque", { ingredients: [{ nom: DINDE, qte: 400, unite: "g" }, { nom: "tomate", qte: 0.8333333, unite: "piece" }] }))
  await w.valider()
  const avant = await tomates()
  await w.choisir(w.a, 12)
  await w.valider()
  assert.ok((await tomates()) <= avant)
})

test("undone then changed again, the cooked dish is still used up; a dish only planned after the cooking is not", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  const avant = await total(w)
  w.mercredi()
  const c = await nouveau(w, "Plat C", dinde(4))
  for (const [a, b, n] of [[w.b, c, 1000], [c, w.b, 0], [w.b, c, 1000]] as const) {
    assert.equal((await remplacer(w, a, b)).status, 200)
    assert.equal(await total(w), avant + n)
  }
  const x = await semaine([14, 14], dinde(4))
  await acheter(x)
  x.a_heure(new Date("2026-11-02T07:00:00Z"))
  const [d, e] = [await nouveau(x, "Plat D", dinde(4)), await nouveau(x, "Plat E", dinde(4))]
  await x.choisir(x.b, 0)
  await x.choisir(d, 14)
  await x.valider()
  await acheter(x)
  await x.choisir(d, 0)
  await x.choisir(e, 14)
  await x.valider()
  assert.equal(await total(x), avant + 1400)
})

test("once every dish that uses an article is cooked, what a dish taken off had used is not asked again", async () => {
  const w = await semaine([14, 14], dinde(4))
  await acheter(w)
  // Plat C, ajouté après les courses, est commencé puis retiré ; les deux autres se cuisinent
  const c = await nouveau(w, "Plat C", dinde(8))
  await w.choisir(w.a, 10)
  await w.choisir(c, 4)
  await w.valider()
  assert.equal(coche(await lire(w)).a_jour, false)
  const cuire = async (id: string) => w.req("PATCH", `${S}/session/${(await lire(w)).menu.session.findIndex((e: any) => e.pour.includes(id)) + 1}`, { fait: true })
  await cuire(c)
  await w.choisir(c, 0)
  await w.choisir(w.a, 14)
  await w.valider()
  // les deux autres restent à cuisiner : il manque ce que C a pris
  assert.equal(coche(await lire(w)).a_jour, false)
  await cuire(w.a)
  assert.equal(coche(await lire(w)).a_jour, false)
  await cuire(w.b)
  assert.equal(coche(await lire(w)).a_jour, true)
})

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

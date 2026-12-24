import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { newFoyer, rawDb } from "./fixtures.ts"

let heure = "2026-10-01T08:00:00Z"
let appli: ReturnType<typeof createApp> | undefined
const api = () => (appli ??= createApp({ now: () => new Date(heure), db: rawDb, data: loadData(new URL("..", import.meta.url)) }))
const call = async (method: string, path: string, body: unknown, jeton: string, decalage?: string) => {
  const r = await api().request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${jeton}`, ...(decalage === undefined ? {} : { "x-decalage": decalage }) }, body: body === undefined ? undefined : JSON.stringify(body) })
  return { status: r.status, body: (await r.json()) as any }
}
const midi = (jour: string) => ({ jour, moment: "midi" })
const soir = (jour: string) => ({ jour, moment: "soir" })
const LOS_ANGELES = "-420"

test("a trip ends at the clock of the phone looking at it: the last dinner in Los Angeles is not over because Paris sleeps", async () => {
  heure = "2026-10-01T08:00:00Z"
  const f = await newFoyer("Maison", "Alex")
  const la = (await call("POST", "/moi/sejours", { nom: "La Californie", debut: midi("2026-10-07"), fin: soir("2026-10-09") }, f.jeton)).body
  // le vendredi à 17 h là-bas, samedi 2 h à Paris
  heure = "2026-10-10T00:00:00Z"
  const vu = async (decalage?: string) => (await call("GET", "/moi/espaces", undefined, la.jeton, decalage)).body
  const [labas, paris, illisible] = [await vu(LOS_ANGELES), await vu(), await vu("demain")]
  assert.deepEqual([labas.ici.sejour.etat, labas.applique], ["en_cours", labas.ici.id])
  assert.equal(paris.ici.sejour.etat, "fini")
  assert.equal(illisible.ici.sejour.etat, "fini")
  // le dîner de ce soir se sert encore, et le séjour peut encore bouger
  const objectif = async (jeton: string, decalage?: string) => (await call("GET", "/semaines/2026-W41", undefined, jeton, decalage)).body.objectif
  assert.ok((await objectif(la.jeton, LOS_ANGELES)) > 0)
  const dates = { debut: midi("2026-10-07"), fin: soir("2026-10-09") }
  assert.equal((await call("PUT", "/foyer/sejour", dates, la.jeton)).status, 400)
  assert.equal((await call("PUT", "/foyer/sejour", dates, la.jeton, LOS_ANGELES)).status, 200)
  // la maison reste à l'heure de Paris, d'où qu'on la regarde
  assert.equal(await objectif(f.jeton, LOS_ANGELES), await objectif(f.jeton))
})

test("a short trip has a budget for its own meals, and it follows its dates", async () => {
  heure = "2026-10-01T08:00:00Z"
  const f = await newFoyer("Maison", "Alex")
  const TOUS = Array(14).fill("maison")
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: TOUS } }, f.jeton)
  await call("PUT", "/foyer/reglages", { budget_max: 140 }, f.jeton)
  const la = (await call("POST", "/moi/sejours", { nom: "Le chalet", debut: soir("2026-10-07"), fin: midi("2026-10-09") }, f.jeton)).body
  const budget = async () => (await call("GET", "/moi", undefined, la.jeton)).body.foyer.reglages.budget_max
  // 10 € par repas à la maison, quatre repas là-bas
  assert.equal(await budget(), 40)
  const dater = (fin: object) => call("PUT", "/foyer/sejour", { debut: soir("2026-10-07"), fin }, la.jeton)
  assert.equal((await dater(midi("2026-10-11"))).status, 200)
  assert.equal(await budget(), 80)
  // au-delà d'un plan, c'est de nouveau un budget par semaine
  await dater(soir("2026-10-20"))
  assert.equal(await budget(), 140)
})

// Une semaine de test à l'horloge réglable : deux personnes à tous les repas, deux plats a et b.
import assert from "node:assert/strict"
import { servicesDe } from "../bc/passe.ts"
import type { Menu } from "../bc/types.ts"
import { createApp, loadData } from "./app.ts"
import { AVANT, newFoyer, PROFIL, rawDb, recette } from "./fixtures.ts"

export const S = "/semaines/2026-W45"
export const TOUT = Array(14).fill("maison")
const data = loadData(new URL("..", import.meta.url))
// mercredi 4 novembre, 9 h à Paris : lundi et mardi sont passés
const MERCREDI = new Date("2026-11-04T08:00:00Z")
export const [LUNDI_MIDI, LUNDI_SOIR, MARDI_SOIR] = [{ jour: 1, moment: "midi" }, { jour: 1, moment: "soir" }, { jour: 2, moment: "soir" }]

export const NOIX = { ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }, { nom: "noix", qte: 100, unite: "g" }] }

export const SANS_VIANDE = { ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }, { nom: "Tomates", qte: 800, unite: "g" }] }

// deux personnes à tous les repas, deux plats a et b
export async function semaine(portions: [number, number], over = {}) {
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
export const services = (menu: Menu, garde: (jour: number) => boolean) =>
  menu.plats
    .flatMap((p) => servicesDe(p).map((x) => ({ ...x, nom: p.nom })))
    .filter((x) => garde(x.r.jour))
    .map((x) => `${x.r.jour} ${x.r.moment} ${x.nom} ${x.parts} ${[...x.mangeurs].sort().join("+")}`)
    .sort()
export const passes = (menu: Menu) => services(menu, (j) => j < 3)
export const servies = (menu: Menu, id: string) => menu.plats.filter((p) => p.id === id).flatMap((p) => [servicesDe(p).reduce((n, x) => n + x.parts, 0), p.portions])

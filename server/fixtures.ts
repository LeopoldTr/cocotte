// L'API de test partagée : chaque fichier de test qui l'importe a sa base PGlite, migrée avant ses tests
import { before } from "node:test"
import { PGlite } from "@electric-sql/pglite"
import { createApp, loadData } from "./app.ts"
import { migrate, type Db } from "./db.ts"
import { ajouterAuCatalogue, type Meta } from "./partage.ts"

// une horloge avant toutes les semaines des tests : chacune est servie dès le lundi midi
export const AVANT = () => new Date("2026-09-01T08:00:00Z")
type Call =(method: string, path: string, body?: unknown, jeton?: string) => Promise<{ status: number; body: any }>
export let call: Call
export let rawDb: Db
export let app: ReturnType<typeof createApp>

before(async () => {
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db)
  rawDb = db
  app = createApp({ now: AVANT, db, data: loadData(new URL("..", import.meta.url)) })
  call = async (method, path, body, jeton) => {
    const headers: Record<string, string> = { "content-type": "application/json" }
    if (jeton) headers.authorization = `Bearer ${jeton}`
    const res = await app.request(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) })
    return { status: res.status, body: res.status === 204 ? null : await res.json() }
  }
})

export const newFoyer = async (nom = "Famille Test", membre = "Alex") => (await call("POST", "/foyers", { nom, membre })).body

export const PROFIL = {
  part: 1,
  regime: "omnivore",
  sans_porc: false,
  allergenes: [],
  repas: ["maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", "maison", null, null, null, null],
  micro_ondes: true,
}
// les n premiers repas de la semaine à la maison (lundi midi, lundi soir, mardi midi…)
export const repas = (n: number) => Array.from({ length: 14 }, (_, i) => (i < n ? "maison" : null))

// sans étapes données, une étape qui cite chaque ingrédient : une recette enregistrée les utilise tous (bc/autonomie.ts)
export const recette = (nom: string, cuisine: string, over: Record<string, unknown> = {}) => {
  const r = {
    nom,
    cuisine,
    portions: 4,
    ingredients: [
      { nom: "filet de dinde", qte: 520, unite: "g" },
      { nom: "riz basmati", qte: 320, unite: "g" },
      { nom: "Tomates", qte: 800, unite: "g" },
      { nom: "huile d'olive", qte: 2, unite: "cs" },
    ],
    frigo_jours: 4,
    congelable: true,
    ...over,
  }
  return { etapes: [{ texte: `Cuire : ${nom}, avec ${(r.ingredients as { nom: string }[]).map((l) => l.nom).join(", ")}`, min: 30 }], ...r }
}

// une recette du catalogue partagé, vérifiée si check la laisse passer
export const auCatalogue = (contenu: ReturnType<typeof recette>, meta: Partial<Meta> = {}) =>
  ajouterAuCatalogue(rawDb, loadData(new URL("..", import.meta.url)), contenu as never, { saisons: [], equipement: [], cle: null, ...meta })

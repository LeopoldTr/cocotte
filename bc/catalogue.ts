import type { CiqualFood } from "../scripts/ciqual.ts"
import { has, norm, num } from "./commun.ts"
import { erreur } from "./problemes.ts"
import { msgCheck as msg } from "./messages/check.ts"
import type { Probleme } from "./problemes.ts"
import { RAYONS } from "./types.ts"
import type { Catalog, Item, Line, Menu, Plat, Reference } from "./types.ts"

const SPOONS = { cs: 1, cc: 1 / 3 }

// nom normalisé → clé ; le serveur mute le catalogue (articles et alias appris), d'où la revérification
const index = new WeakMap<Catalog, Map<string, string>>()

const indexer = (cat: Catalog) => {
  // inversées : à nom égal, le premier article gagne, comme le scan
  const paires = Object.entries(cat).flatMap(([k, it]) => [k, ...(it.alias ?? [])].map((nom): [string, string] => [norm(nom), k]))
  const m = new Map(paires.reverse())
  index.set(cat, m)
  return m
}

const nomme = (cat: Catalog, k: string, n: string) => k in cat && (norm(k) === n || !!cat[k].alias?.some((a) => norm(a) === n))

// index absent ou périmé : scan linéaire, puis réindexation si le nom existe
const rescanner = (cat: Catalog, n: string) => {
  const key = Object.keys(cat).find((c) => nomme(cat, c, n))
  if (key !== undefined) indexer(cat)
  return key
}

const paire = (cat: Catalog, key: string | undefined): [string, Item] | undefined => (key === undefined ? undefined : [key, cat[key]])

export function lookup(cat: Catalog, nom: string): [string, Item] | undefined {
  const n = norm(nom)
  const k = (index.get(cat) ?? indexer(cat)).get(n) ?? ""
  return paire(cat, nomme(cat, k, n) ? k : rescanner(cat, n))
}

export const groupOf = (cat: string, ref: Reference) => Object.keys(ref.groupes).find((g) => cat in ref.groupes[g].ref)

export function itemErrors(nom: string, it: Item, ref: Reference): Probleme[] {
  const e: Probleme[] = []
  if (!["g", "ml", "piece"].includes(it.unite)) e.push(erreur("catalogue", msg.uniteInvalide(nom, it.unite)))
  if (!(it.prix > 0 && Number.isFinite(it.prix))) e.push(erreur("catalogue", msg.prixInvalide(nom)))
  const group = groupOf(it.cat, ref)
  if (!group && !ref.autres.includes(it.cat)) e.push(erreur("catalogue", msg.categorieInconnue(nom, it.cat)))
  if (!(RAYONS as readonly string[]).includes(it.rayon)) e.push(erreur("catalogue", msg.rayonInconnu(nom, it.rayon)))
  if (it.comestible !== undefined && !(it.comestible > 0 && it.comestible <= 1)) e.push(erreur("catalogue", msg.champInvalide(nom, "comestible")))
  for (const k of ["vendu_par", "poids_piece", "densite", "garde_achat"] as const) {
    const v = it[k]
    if (v !== undefined && !(v > 0)) e.push(erreur("catalogue", msg.champInvalide(nom, k)))
  }
  if (it.unite === "piece" && group && !((it.poids_piece ?? 0) > 0)) e.push(erreur("catalogue", msg.poidsPieceManquant(nom)))
  return e
}

export function toUnit(l: Line, it: Item): number | null {
  if (l.unite === it.unite) return l.qte
  const spoon = SPOONS[l.unite as keyof typeof SPOONS]
  // ponytail: 15 g ou ml par cuillère à soupe par défaut, g_par_cs pour les poudres
  if (spoon && it.unite !== "piece") return l.qte * spoon * (it.g_par_cs ?? 15)
  if (it.poids_piece && l.unite === "piece" && it.unite === "g") return l.qte * it.poids_piece
  if (it.poids_piece && l.unite === "g" && it.unite === "piece") return l.qte / it.poids_piece
  // ce qui se vend au litre est liquide ou crémeux : « 150 g de crème » se pèse comme 150 ml
  if (l.unite === "g" && it.unite === "ml") return l.qte / (it.densite ?? 1)
  return null
}

export function grams(l: Line, it: Item): number {
  const q = toUnit(l, it) ?? 0
  if (it.unite === "piece") return q * (it.poids_piece ?? 0)
  return it.unite === "ml" ? q * (it.densite ?? 1) : q
}

// Les lignes du plat, prépas comprises, que le catalogue connaît, avec leur clé et leur article.
export const lignesConnues = (m: Menu, p: Plat, cat: Catalog) =>
  effective(m, p).flatMap((l) => {
    const found = lookup(cat, l.nom)
    return found ? [{ l, key: found[0], it: found[1] }] : []
  })

export function effective(m: Menu, p: Plat): Line[] {
  const shared = (m.preparations ?? []).flatMap((prep) => {
    const f = prep.repartition[p.id]
    return f ? prep.ingredients.map((l) => ({ ...l, qte: l.qte * f })) : []
  })
  return [...p.ingredients, ...shared]
}

export const unitPrice = (it: Item) => (it.unite === "piece" ? it.prix : it.prix / 1000)
export const packOf = (it: Item) => it.vendu_par ?? (it.unite === "piece" ? 1 : (it.poids_piece ?? 0))

export function searchCiqual(table: Record<string, CiqualFood>, term: string, limit = 15): [string, CiqualFood][] {
  const words = norm(term).split(" ").filter(Boolean)
  return Object.entries(table)
    .filter(([, f]) => words.every((w) => has(f.nom, w)))
    .sort(([, a], [, b]) => a.nom.length - b.nom.length)
    .slice(0, limit)
}

export function catalogLines(cat: Catalog, table: Record<string, CiqualFood>, term: string): string[] {
  return Object.entries(cat)
    .filter(([k, it]) => !term || has(k, term) || it.alias?.some((a) => has(a, term)))
    .map(([k, it]) => {
      const price = `${num(it.prix)} €/${it.unite === "piece" ? "pièce" : it.unite === "g" ? "kg" : "l"}`
      const food = it.ciqual ? table[it.ciqual] : undefined
      if (!it.ciqual) return `${k} → SANS CODE CIQUAL · ${price}`
      if (!food) return `${k} → ${it.ciqual} CODE CIQUAL INCONNU · ${price}`
      const drift = it.ciqual_nom !== food.nom ? ` · NOM CIQUAL DIFFÉRENT (attendu « ${it.ciqual_nom} »)` : ""
      const note = it.ciqual_note ? ` · ≈ ${it.ciqual_note}` : ""
      return `${k} → ${it.ciqual} · ${food.nom} · ${Math.round(food.kcal ?? 0)} kcal/100 g · ${price}${note}${drift}`
    })
}

import { grams, lookup } from "./catalogue.ts"
import { norm } from "./commun.ts"
import type { Catalog, Line } from "./types.ts"

// Une recette vue comme sa structure (ingrédients canoniques pondérés, techniques), comme DishCOVER : deux plats se comparent là-dessus, pas sur leur titre.

export type Structure = { poids: Record<string, number>; techniques: string[] }

// les gestes qui font le plat, lus dans le texte des étapes ou du concept
const TECHNIQUES: Record<string, RegExp> = {
  four: /\b(four|enfourn\w*|gratin\w*|roti\w*|rotir)\b/,
  mijote: /\b(mijot\w*|braise\w*|braiser|fremi\w*|compot\w*|ragout|cocotte|daube|tajine|curry)\b/,
  saute: /\b(poel\w*|saisi\w*|saisir|sauter|sautez|wok|revenir)\b/,
  frit: /\b(frire|frit\w*|friture|beignet\w*)\b/,
  vapeur: /\bvapeur\b/,
  grill: /\b(grill\w*|plancha|barbecue|brochette\w*)\b/,
  poche: /\b(poch\w*|bouillir|bouillon|soupe|potage)\b/,
  mixe: /\b(mix\w*|blender|veloute|houmous|puree)\b/,
  cru: /\b(cru|crus|crue|crues|salade|tartare|ceviche|marin\w*)\b/,
}

export const techniques = (texte: string) => Object.keys(TECHNIQUES).filter((t) => TECHNIQUES[t].test(norm(texte)))

// un pluriel absent du catalogue retrouve son singulier
const singulier = (nom: string) => nom.replace(/(\p{L}{4,})[sx]\b/gu, "$1")
const article = (cat: Catalog, nom: string) => lookup(cat, nom) ?? lookup(cat, singulier(nom))
const cle = (cat: Catalog, nom: string) => article(cat, nom)?.[0] ?? norm(singulier(nom))

const masse = (l: Line, cat: Catalog) => {
  const it = article(cat, l.nom)?.[1]
  if (!it) return l.qte
  return (it.placard ? 0.1 : 1) * grams(l, it)
}
const somme = (xs: number[]) => xs.reduce((s, x) => s + x, 0)

// Part de chaque ingrédient dans la masse du plat ; le placard (sel, huile, épices) ne fait pas le plat et compte peu
export function structure(r: { ingredients: Line[]; etapes: { texte: string }[] }, cat: Catalog): Structure {
  const masses = new Map<string, number>()
  for (const l of r.ingredients) masses.set(cle(cat, l.nom), (masses.get(cle(cat, l.nom)) ?? 0) + masse(l, cat))
  const total = Math.max(somme([...masses.values()]), 1e-9)
  return { poids: Object.fromEntries([...masses].map(([k, g]) => [k, g / total])), techniques: techniques(r.etapes.map((e) => e.texte).join(" ")) }
}

// Un concept n'a que ses ingrédients principaux, à parts égales, et sa technique
export function structureConcept(c: { ingredients: string[]; technique: string }, cat: Catalog): Structure {
  const cles = [...new Set(c.ingredients.map((n) => cle(cat, n)))]
  return { poids: Object.fromEntries(cles.map((k) => [k, 1 / (cles.length || 1)])), techniques: techniques(c.technique) }
}

// Les k ingrédients les plus lourds à parts égales : ce qu'un concept peut comparer à une recette écrite
export function principaux(s: Structure, k = 4): Structure {
  const cles = Object.entries(s.poids)
    .sort((a, b) => b[1] - a[1])
    .slice(0, k)
    .map(([c]) => c)
  return { poids: Object.fromEntries(cles.map((c) => [c, 1 / cles.length])), techniques: s.techniques }
}

const jaccard = (a: string[], b: string[]) => {
  const union = new Set([...a, ...b]).size
  return union ? a.filter((x) => b.includes(x)).length / union : 1
}
const poids = (p: Record<string, number>, k: string) => p[k] ?? 0
const jaccardPondere = (a: Record<string, number>, b: Record<string, number>) => {
  const cles = [...new Set([...Object.keys(a), ...Object.keys(b)])]
  const max = somme(cles.map((k) => Math.max(poids(a, k), poids(b, k))))
  return max ? somme(cles.map((k) => Math.min(poids(a, k), poids(b, k)))) / max : 1
}

// 0 = même plat, 1 = rien en commun : Jaccard pondéré des ingrédients (80 %) et Jaccard des techniques (20 %)
export const distance = (a: Structure, b: Structure) => 0.8 * (1 - jaccardPondere(a.poids, b.poids)) + 0.2 * (1 - jaccard(a.techniques, b.techniques))

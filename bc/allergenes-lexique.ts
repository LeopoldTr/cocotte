import { ORDINAIRES } from "./allergenes-fautes.ts"
import { FAMILLES } from "./allergenes-familles.ts"
import { MOTS, NEUTRES } from "./allergenes-mots.ts"
import { norm } from "./commun.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene, Catalog } from "./types.ts"

// Les mots d'allergènes et la façon de les reconnaître dans un texte : accents, pluriel, mot collé à un nombre, faute d'une lettre.

const LUS_MAX = 20_000
export const racine = (w: string) => (w.length > 3 ? w.replace(/[sx]+$/, "") : w)
export const cleDe = (terme: string) => (norm(terme).match(/\d+|[a-z]+/g) ?? []).map(racine).join(" ")

// couvre : l'expression remplace les mots qu'elle contient ; pas un article appris, dont les allergènes ne sont pas vérifiés
export type Terme = { allergenes: Set<Allergene>; couvre: boolean }
// mots : tous ceux du lexique, qui ne sont donc pas des fautes ; cibles : ceux qu'une faute peut cacher ; corriges : ce qu'on a déjà cherché
export type Lexique = { version: number; termes: Map<string, Terme>; max: number; mots: Set<string>; cibles: string[]; corriges: Map<string, string> }

// le serveur ajoute des articles et des alias appris au catalogue en mémoire : le lexique se refait quand son compte change
const taille = (xs?: unknown[]) => xs?.length ?? 0
const versionDe = (cat: Catalog) => Object.values(cat).reduce((v, it) => v + 1 + taille(it.alias) * 1e4 + taille(it.allergenes) * 1e8, 0)

const nomsDe = (cat: Catalog) => Object.entries(cat).flatMap(([nom, it]) => [nom, ...(it.alias ?? [])].map((x) => ({ x, allergenes: it.allergenes ?? [], couvre: !it.appris })))

function termesDe(cat: Catalog): Map<string, Terme> {
  const termes = new Map<string, Terme>()
  const mots = ALLERGENES.flatMap((a) => MOTS[a].map((x) => ({ x, allergenes: [a], couvre: true })))
  const familles = FAMILLES.flatMap(({ allergenes, mots }) => mots.map((x) => ({ x, allergenes, couvre: true })))
  for (const [cle, xs] of Map.groupBy([...nomsDe(cat), ...mots, ...familles], ({ x }) => cleDe(x))) termes.set(cle, { allergenes: new Set(xs.flatMap((x) => x.allergenes)), couvre: xs.some((x) => x.couvre) })
  for (const x of NEUTRES) termes.set(cleDe(x), { allergenes: new Set(), couvre: true })
  return termes
}

// un mot plus court a trop de voisins ordinaires (« pain » et « main »)
const FAUTE_MIN = 5
const CIBLE_MIN = 6

function construire(cat: Catalog): Lexique {
  const termes = termesDe(cat)
  const cles = [...termes.keys()]
  const cibles = [...termes].filter(([cle, t]) => t.allergenes.size && t.couvre && cle.length >= CIBLE_MIN && !cle.includes(" ")).map(([cle]) => cle)
  return { version: versionDe(cat), termes, max: Math.max(...cles.map((c) => c.split(" ").length)), mots: new Set(cles.flatMap((c) => c.split(" "))), cibles, corriges: new Map() }
}

const lexiques = new WeakMap<Catalog, Lexique>()
export function lexiqueDe(cat: Catalog): Lexique {
  const connu = lexiques.get(cat)
  if (connu?.version === versionDe(cat)) return connu
  const neuf = construire(cat)
  lexiques.set(cat, neuf)
  return neuf
}

// une lettre en trop, en moins, changée, ou deux lettres voisines inversées ; la première est juste, sinon « boisson » serait « poisson »
const voisins = (a: string, b: string) => a[0] === b[0] && Math.abs(a.length - b.length) <= 1
const commun = (a: string, b: string) => {
  const n = [...a].findIndex((c, i) => c !== b[i])
  return n < 0 ? a.length : n
}
const envers = (s: string) => [...s].reverse().join("")
function uneFaute(a: string, b: string): boolean {
  if (!voisins(a, b)) return false
  const i = commun(a, b)
  // ce qui reste une fois le début puis la fin communs retirés
  const [x, y] = [envers(a.slice(i)), envers(b.slice(i))]
  const j = commun(x, y)
  const [resteA, resteB] = [x.slice(j), y.slice(j)]
  return Math.max(resteA.length, resteB.length) <= 1 || (resteA.length === 2 && resteA === envers(resteB))
}

// retient ce qui a déjà été calculé, sans grossir sans fin
export function memo<V>(connus: Map<string, V>, cle: string, calcul: () => V): V {
  const deja = connus.get(cle)
  if (deja !== undefined) return deja
  if (connus.size >= LUS_MAX) connus.clear()
  const neuf = calcul()
  connus.set(cle, neuf)
  return neuf
}

const ordinaires = new Set(ORDINAIRES.map(cleDe))
const connu = (r: string, { mots }: Lexique) => r.length < FAUTE_MIN || mots.has(r) || ordinaires.has(r)

// le mot d'allergène qu'une faute d'une lettre cache, ou le mot tel quel
function corriger(r: string, lexique: Lexique): string {
  if (connu(r, lexique)) return r
  return memo(lexique.corriges, r, () => lexique.cibles.find((c) => uneFaute(r, c)) ?? r)
}

// les recettes redisent les mêmes mots : chacun n'est normalisé qu'une fois
const normalises = new Map<string, string>()
export const normDe = (brut: string) => memo(normalises, brut, () => norm(brut))

export type Mot = { mot: string; racine: string; debut: number; fin: number }

// « 200gcacahuètes » : l'unité collée se retire quand ce qui la suit est un mot du lexique, et que le tout n'en est pas un (« 2gambas »)
function uniteCollee(mot: string, lexique: Lexique): number {
  const m = /^(kg|mg|ml|cl|dl|g|l)([a-z]{3,})$/.exec(mot)
  return m && !lexique.mots.has(racine(mot)) && lexique.mots.has(racine(m[2])) ? m[1].length : 0
}

export function motsDe(texte: string, lexique: Lexique): Mot[] {
  let finNombre = -1
  return [...texte.matchAll(/\p{N}+|\p{L}+/gu)].map((m) => {
    const entier = normDe(m[0])
    const n = m.index === finNombre ? uniteCollee(entier, lexique) : 0
    const mot = entier.slice(n)
    const fin = m.index + m[0].length
    if (/^\p{N}/u.test(m[0])) finNombre = fin
    return { mot, racine: corriger(racine(mot), lexique), debut: m.index + n, fin }
  })
}

// de i à j, une expression du lexique ; seule la plus longue compte quand elle couvre les autres
export type Occurrence = { i: number; j: number; cle: string } & Terme
const expressionsEn = (mots: Mot[], i: number, { termes, max }: Lexique): Occurrence[] =>
  Array.from({ length: Math.min(max, mots.length - i) }, (_, n) => i + n + 1).flatMap((j) => {
    const cle = mots.slice(i, j).map((m) => m.racine).join(" ")
    const terme = termes.get(cle)
    return terme ? [{ i, j, cle, ...terme }] : []
  })
const couverte = (o: Occurrence, x: Occurrence) => x.couvre && x.i <= o.i && x.j >= o.j && x.j - x.i > o.j - o.i
export const occurrences = (mots: Mot[], lexique: Lexique) => mots.flatMap((_, i) => expressionsEn(mots, i, lexique)).filter((o, _, os) => !os.some((x) => couverte(o, x)))

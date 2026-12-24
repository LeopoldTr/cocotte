import { ORDINAIRES } from "./allergenes-fautes.ts"
import { FAMILLES } from "./allergenes-familles.ts"
import { MOTS, NEUTRES } from "./allergenes-mots.ts"
import { norm } from "./commun.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene, Catalog } from "./types.ts"

// Les mots d'allergènes et la façon de les reconnaître dans un texte : accents, pluriel, mot collé à un nombre, lettres doublées ou inversées, faute d'une lettre, expression collée.

const LUS_MAX = 20_000
// « St », « Ste », « Saint » et « Sainte » s'écrivent l'un pour l'autre dans les noms de fromages
const SAINTS = new Set(["st", "ste", "saint", "sainte", "saints", "saintes"])
// « Salers », le fromage, n'est pas le pluriel de « saler »
export const racine = (w: string) => (SAINTS.has(w) ? "saint" : w.length > 3 && w !== "salers" ? w.replace(/[sx]+$/, "") : w)
export const cleDe = (terme: string) => (norm(terme).match(/\d+|[a-z]+/g) ?? []).map(racine).join(" ")

// couvre : l'expression remplace les mots qu'elle contient ; pas un article appris, dont les allergènes ne sont pas vérifiés
export type Terme = { allergenes: Set<Allergene>; couvre: boolean }
// mots : tous ceux du lexique, qui ne sont donc pas des fautes, sauf ceux d'un nom que personne n'a vérifié ; cibles et voisins : les mots et les expressions qu'une faute peut cacher ; colles : la clé d'une expression écrite d'un bloc ; corriges, proches : ce qu'on a déjà cherché
type Cible = { cle: string; bloc: string; n: number }
export type Lexique = { version: number; termes: Map<string, Terme>; max: number; mots: Set<string>; cibles: Cible[]; colles: Map<string, string>; voisins: Map<string, Cible[]>; corriges: Map<string, string>; proches: Map<string, string> }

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

// ce qui reste d'un mot ou d'une expression quand on oublie espaces, tirets et lettres doublées : « hot-dog » et « hotdog », « crème » et « cremme »
const blocDe = (cle: string) => cle.replaceAll(" ", "").replace(/([a-z])\1+/g, "$1")
// plus court, un mot a trop de voisins ordinaires : une lettre fausse ne se cherche que dans un mot long, une expression ne se recolle qu'à partir de 6 lettres
const COURT = 4
const LONG = 6
const EXPRESSION = 7

const cibleDe = (cle: string): Cible => ({ cle, bloc: blocDe(cle), n: cle.split(" ").length })
const verifie = (t: Terme) => t.couvre || t.allergenes.size > 0

function construire(cat: Catalog): Lexique {
  const termes = termesDe(cat)
  const cles = [...termes.keys()]
  const allergenes = [...termes].filter(([, t]) => t.allergenes.size && t.couvre).map(([cle]) => cibleDe(cle))
  return {
    version: versionDe(cat),
    termes,
    max: Math.max(...cles.map((c) => c.split(" ").length)),
    mots: new Set([...termes].filter(([, t]) => verifie(t)).flatMap(([c]) => c.split(" "))),
    cibles: allergenes.filter((c) => c.n === 1 && c.cle.length >= COURT),
    colles: new Map(allergenes.filter((c) => c.bloc.length >= LONG).map((c) => [c.bloc, c.cle])),
    voisins: Map.groupBy(allergenes.filter((c) => c.n > 1 && c.bloc.length >= EXPRESSION), (c) => c.bloc[0]),
    corriges: new Map(),
    proches: new Map(),
  }
}

const lexiques = new WeakMap<Catalog, Lexique>()
export function lexiqueDe(cat: Catalog): Lexique {
  const connu = lexiques.get(cat)
  if (connu?.version === versionDe(cat)) return connu
  const neuf = construire(cat)
  lexiques.set(cat, neuf)
  return neuf
}

const commun = (a: string, b: string) => {
  const n = [...a].findIndex((c, i) => c !== b[i])
  return n < 0 ? a.length : n
}
const envers = (s: string) => [...s].reverse().join("")
// ce qui distingue deux mots une fois le début puis la fin communs retirés
function ecart(a: string, b: string): [string, string] {
  const i = commun(a, b)
  const [x, y] = [envers(a.slice(i)), envers(b.slice(i))]
  const j = commun(x, y)
  return [x.slice(j), y.slice(j)]
}
// deux lettres voisines inversées : « ouef »
const inverse = (a: string, b: string) => {
  const [x, y] = ecart(a, b)
  return x.length === 2 && x === envers(y)
}
// une lettre en trop, en moins, changée ou inversée ; la première est juste, sinon « boisson » serait « poisson »
const uneFaute = (a: string, b: string) => a[0] === b[0] && Math.abs(a.length - b.length) <= 1 && (Math.max(...ecart(a, b).map((x) => x.length)) <= 1 || inverse(a, b))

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
const repertorie = (r: string, { mots }: Lexique) => mots.has(r) || ordinaires.has(r)
const connu = (r: string, lexique: Lexique) => r.length < COURT || repertorie(r, lexique)

const lettreFausse = (r: string, c: Cible) => r.length >= LONG - 1 && c.cle.length >= LONG && uneFaute(r, c.cle)
// une lettre fausse et une doublée à la fois, si le mot reste long une fois ses doubles retirées : « cacahouettte »
const blocFaux = (bloc: string, c: Cible) => Math.min(bloc.length, c.bloc.length) >= LONG && uneFaute(bloc, c.bloc)
const cache = (r: string, bloc: string, c: Cible) => inverse(r, c.cle) || lettreFausse(r, c) || blocFaux(bloc, c)

// le mot d'allergène qu'une faute cache, ou le mot tel quel
function corriger(r: string, lexique: Lexique): string {
  if (connu(r, lexique)) return r
  return memo(lexique.corriges, r, () => {
    const bloc = blocDe(r)
    // la même graphie aux lettres doublées près d'abord : « cremme » est « crème » avant d'être autre chose
    return (lexique.cibles.find((c) => c.bloc === bloc) ?? lexique.cibles.find((c) => cache(r, bloc, c)))?.cle ?? r
  })
}

// des mots tous connus ne cachent rien : « en grains » n'est pas de l'engrain
// l'expression que des mots collés, séparés ou mal écrits cachent : « hotdog », « Saint-Jaques », « nuoc-man » ; vide s'il n'y en a pas
function approcher(mots: Mot[], lexique: Lexique): string {
  const bruts = mots.map((m) => m.brut)
  const bloc = blocDe(bruts.join(" "))
  if (bloc.length < LONG || bruts.every((b) => repertorie(b, lexique))) return ""
  return memo(lexique.proches, bruts.join(" "), () => lexique.colles.get(bloc) ?? voisine(bruts, bloc, lexique))
}
// une faute dans une expression ne se cherche qu'entre expressions du même nombre de mots, ou écrites d'un bloc
const comparable = (n: number, c: Cible) => n === 1 || n === c.n
function voisine(bruts: string[], bloc: string, lexique: Lexique): string {
  return lexique.voisins.get(bloc[0])?.find((c) => comparable(bruts.length, c) && uneFaute(bloc, c.bloc))?.cle ?? ""
}

// les recettes redisent les mêmes mots : chacun n'est normalisé qu'une fois
const normalises = new Map<string, string>()
const normDe = (brut: string) => memo(normalises, brut, () => norm(brut))

// brut : la racine telle qu'écrite ; racine : une fois la faute corrigée
export type Mot = { mot: string; brut: string; racine: string; debut: number; fin: number }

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
    const brut = racine(mot)
    return { mot, brut, racine: corriger(brut, lexique), debut: m.index + n, fin }
  })
}

// de i à j, une expression du lexique ; seule la plus longue compte quand elle couvre les autres
export type Occurrence = { i: number; j: number; cle: string } & Terme
const expressionsEn = (mots: Mot[], i: number, lexique: Lexique): Occurrence[] =>
  Array.from({ length: Math.min(lexique.max, mots.length - i) }, (_, n) => i + n + 1).flatMap((j) => {
    const lus = mots.slice(i, j)
    const exacte = lus.map((m) => m.racine).join(" ")
    const cle = lexique.termes.has(exacte) ? exacte : approcher(lus, lexique)
    const terme = lexique.termes.get(cle)
    return terme ? [{ i, j, cle, ...terme }] : []
  })
const couverte = (o: Occurrence, x: Occurrence) => x.couvre && x.i <= o.i && x.j >= o.j && x.j - x.i > o.j - o.i
export const occurrences = (mots: Mot[], lexique: Lexique) => mots.flatMap((_, i) => expressionsEn(mots, i, lexique)).filter((o, _, os) => !os.some((x) => couverte(o, x)))

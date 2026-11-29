import { lookup, toUnit } from "./catalogue.ts"
import { norm } from "./commun.ts"
import { etapes as msg } from "./messages/etapes.ts"
import { enFrancais } from "./messages.ts"
import type { Texte } from "./messages.ts"
import type { Catalog, Item, Line } from "./types.ts"

// Une recette se cuisine seule : ses étapes ne dosent que ce qu'elle apporte, dans sa quantité, et chacun de ses ingrédients sert quelque part.

export type RecetteEcrite = { ingredients: Line[]; etapes: { texte: string }[]; jour_j?: string; rangement?: string }

// au-delà, l'étape sert aussi une autre recette ; en deçà, c'est l'arrondi d'une conversion
const MARGE = 1.15
// sel, poivre et eau se prennent sans se compter
const LIBRES = new Set(["sel", "poivre", "eau"])
// mots qui ne désignent pas l'aliment : « bœuf haché 5 % » est nommé par « bœuf », « filet de dinde » par « dinde »
const VIDES = new Set(["frais", "fraiche", "seche", "cuit", "cuite", "conserve", "boite", "tranche", "nature", "plat", "moulu", "moulue", "poudre", "filet", "morceau", "entier", "entiere", "doux", "douce", "chair", "ferme", "tendre", "hache", "grecque"])

const DOSE = /(?<![\d,./]|\d[  ])(\d+\/\d+|\d{1,3}(?:[  ]\d{3})+|\d+(?:[,.]\d+)?)\s?(kg|g|ml|cl|L|cs|cc)\s+(?:de |d'|d’|du |des )?(?=([^.;,:()+]+))/gu
const EN_BASE: Record<string, [number, string]> = { kg: [1000, "g"], cl: [10, "ml"], L: [1000, "ml"] }
const nombre = (n: string) => (n.includes("/") ? Number(n.split("/")[0]) / Number(n.split("/")[1]) : Number(n.replace(/\s/gu, "").replace(",", ".")))
const singulier = (w: string) => w.replace(/(?<=..)[sx]$/, "")
const mots = (n: string) => n.split(" ").map((w) => `${singulier(w)}(?:s|x)?`).join(" ")

type Nom = { cle: string; n: string; debut: RegExp }
type Article = { cle: string; noms: Nom[]; total: number; unite: string }
const nom = (cle: string, raw: string): Nom => ({ cle, n: norm(raw), debut: new RegExp(`^ ${mots(norm(raw))} `) })

// tous les noms du catalogue, les plus longs d'abord (« oignon rouge » avant « oignon ») ; le serveur apprend des articles, d'où la taille en clé
const index = new WeakMap<Catalog, { taille: number; noms: Nom[] }>()
function nomsDu(catalog: Catalog): Nom[] {
  const taille = Object.keys(catalog).length
  const deja = index.get(catalog)
  if (deja?.taille === taille) return deja.noms
  const noms = Object.entries(catalog)
    .flatMap(([cle, it]) => [cle, ...(it.alias ?? [])].map((raw) => nom(cle, raw)))
    .filter((x) => x.n)
    .sort((a, b) => b.n.length - a.n.length)
  index.set(catalog, { taille, noms })
  return noms
}

const nouvel = (cle: string, it: Item): Article => ({ cle, noms: [cle, ...(it.alias ?? [])].map((raw) => nom(cle, raw)), total: 0, unite: it.unite })

// les articles de la recette, quantités cumulées dans l'unité du catalogue (Infinity si elle ne se convertit pas : l'article compte, sa quantité ne se compare pas)
function articles(ingredients: Line[], catalog: Catalog): Article[] {
  const par = new Map<string, Article>()
  const trouves = ingredients.flatMap((l) => {
    const t = lookup(catalog, l.nom)
    return t ? [{ l, cle: t[0], it: t[1] }] : []
  })
  for (const { l, cle, it } of trouves) {
    const a = par.get(cle) ?? nouvel(cle, it)
    a.total += toUnit(l, it) ?? Infinity
    par.set(cle, a)
  }
  return [...par.values()]
}

const premier = (suite: string, noms: Nom[]) => {
  const t = ` ${norm(suite)} `
  return noms.find((x) => x.debut.test(t))
}

// une dose d'un aliment générique (« 200 g de riz ») désigne l'article de la recette qui commence par lui (« riz basmati »)
const designe = (autre: Nom, arts: Article[]) => arts.some((a) => a.noms.some((x) => autre.debut.test(` ${x.n} `)))
// un seul mot (« bouillon » de cuisson, « pâte » à crêpes, « béchamel » faite maison) nomme aussi ce que la recette prépare : seul un nom précis est un intrus
const intrus = (autre: Nom, arts: Article[]) => autre.n.includes(" ") && !LIBRES.has(autre.cle) && !designe(autre, arts)

type Dose = { i: number; n: string; u: string; suite: string }

// une dose d'un article de la recette : au plus ce qu'elle en apporte
function trop(d: Dose, a: Article, catalog: Catalog): Texte[] {
  const [facteur, unite] = EN_BASE[d.u] ?? [1, d.u]
  const dose = toUnit({ nom: a.cle, qte: nombre(d.n) * facteur, unite }, catalog[a.cle]) ?? 0
  return dose > a.total * MARGE ? [msg.doseTrop(d.i, d.n, d.u, a.cle, Math.round(a.total * 10) / 10, a.unite)] : []
}

// une dose d'autre chose : un intrus si le catalogue le nomme précisément
function ailleurs(d: Dose, arts: Article[], catalog: Catalog): Texte[] {
  const autre = premier(d.suite, nomsDu(catalog))
  return autre && intrus(autre, arts) ? [msg.doseIntruse(d.i, d.n, d.u, autre.cle)] : []
}

function doses(texte: string, i: number, arts: Article[], catalog: Catalog): Texte[] {
  const siens = arts.flatMap((a) => a.noms).sort((a, b) => b.n.length - a.n.length)
  return [...texte.matchAll(DOSE)].flatMap(([, n, u, suite]) => {
    const d = { i, n, u, suite }
    const a = arts.find((x) => x.cle === premier(suite, siens)?.cle)
    return a ? trop(d, a, catalog) : ailleurs(d, arts, catalog)
  })
}

// nommé par son nom, un alias ou un mot qui porte l'aliment (« le bœuf » pour « bœuf haché 5 % »)
const porteur = (w: string, presents: Set<string>) => w.length >= 3 && !VIDES.has(singulier(w)) && presents.has(singulier(w))
const cite = (a: Article, texte: string) => {
  const presents = new Set(texte.split(" ").map(singulier))
  return a.noms.some((x) => new RegExp(` ${mots(x.n)} `).test(` ${texte} `) || x.n.split(" ").some((w) => porteur(w, presents)))
}

export function etapesIncoherentesT(r: RecetteEcrite, catalog: Catalog): Texte[] {
  const arts = articles(r.ingredients, catalog)
  // ce qui se prépare au service (garniture, sauce minute) peut n'être nommé que dans le jour J
  const texte = norm([...r.etapes.map((e) => e.texte), r.jour_j ?? "", r.rangement ?? ""].join(" "))
  const oublies = arts.filter((a) => !LIBRES.has(a.cle) && !cite(a, texte))
  return [...r.etapes.flatMap((e, i) => doses(e.texte, i, arts, catalog)), ...oublies.map((a) => msg.jamaisCite(a.cle))]
}

export const etapesIncoherentes = (r: RecetteEcrite, catalog: Catalog): string[] => enFrancais(etapesIncoherentesT(r, catalog))

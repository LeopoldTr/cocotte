import { EMOJIS, FAITS_MAISON, GENERIQUES, MOTS, NEUTRES } from "./allergenes-mots.ts"
import { lookup } from "./catalogue.ts"
import { norm } from "./commun.ts"
import { lieux } from "./messages/regimes.ts"
import type { Texte } from "./messages.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene, Catalog, Line } from "./types.ts"

// Un allergène écrit dans un texte de la recette sans figurer dans ses ingrédients. Dans le doute, il compte : seule une négation qui porte clairement sur le mot l'écarte.

// Une recette telle qu'on la lit : tous ses textes comptent, d'où qu'elle vienne (base, assistant, menu validé)
export type RecetteLue = { ingredients: Line[]; nom?: string; description?: string; cuisine?: string; etapes?: { texte: string; titre?: string }[]; jour_j?: string; rangement?: string }

const LUS_MAX = 20_000
const racine = (w: string) => (w.length > 3 ? w.replace(/[sx]+$/, "") : w)
const cleDe = (terme: string) => norm(terme).split(" ").map(racine).join(" ")

// couvre : l'expression remplace les mots qu'elle contient ; pas un article appris, dont les allergènes ne sont pas vérifiés
type Terme = { allergenes: Set<Allergene>; couvre: boolean }
type Lexique = { version: number; termes: Map<string, Terme>; max: number; lus: Map<string, Mention[]> }
type Mention = { allergene: Allergene; mot: string; cle: string }

// le serveur ajoute des articles et des alias appris au catalogue en mémoire : le lexique se refait quand son compte change
const taille = (xs?: unknown[]) => xs?.length ?? 0
const versionDe = (cat: Catalog) => Object.values(cat).reduce((v, it) => v + 1 + taille(it.alias) * 1e4 + taille(it.allergenes) * 1e8, 0)

const nomsDe = (cat: Catalog) => Object.entries(cat).flatMap(([nom, it]) => [nom, ...(it.alias ?? [])].map((x) => ({ x, allergenes: it.allergenes ?? [], couvre: !it.appris })))

function construire(cat: Catalog): Lexique {
  const termes = new Map<string, Terme>()
  const mots = ALLERGENES.flatMap((a) => MOTS[a].map((x) => ({ x, allergenes: [a], couvre: true })))
  for (const [cle, xs] of Map.groupBy([...nomsDe(cat), ...mots], ({ x }) => cleDe(x))) termes.set(cle, { allergenes: new Set(xs.flatMap((x) => x.allergenes)), couvre: xs.some((x) => x.couvre) })
  for (const x of NEUTRES) termes.set(cleDe(x), { allergenes: new Set(), couvre: true })
  return { version: versionDe(cat), termes, max: Math.max(...[...termes.keys()].map((c) => c.split(" ").length)), lus: new Map() }
}

const lexiques = new WeakMap<Catalog, Lexique>()
function lexiqueDe(cat: Catalog): Lexique {
  const connu = lexiques.get(cat)
  if (connu?.version === versionDe(cat)) return connu
  const neuf = construire(cat)
  lexiques.set(cat, neuf)
  return neuf
}

// coupe : une ponctuation ou une fin de ligne sépare ce mot du précédent
// les recettes redisent les mêmes mots : chacun n'est normalisé qu'une fois
const normalises = new Map<string, string>()
const normDe = (brut: string) => {
  const connu = normalises.get(brut)
  if (connu !== undefined) return connu
  if (normalises.size >= LUS_MAX) normalises.clear()
  const mot = norm(brut)
  normalises.set(brut, mot)
  return mot
}
type Mot = { mot: string; racine: string; debut: number; fin: number }
const motsDe = (texte: string): Mot[] =>
  [...texte.matchAll(/[\p{L}\p{N}]+/gu)].map((m) => {
    const mot = normDe(m[0])
    return { mot, racine: racine(mot), debut: m.index, fin: m.index + m[0].length }
  })

// de i à j, une expression du lexique ; seule la plus longue compte quand elle couvre les autres
type Occurrence = { i: number; j: number; cle: string } & Terme
const expressionsEn = (mots: Mot[], i: number, { termes, max }: Lexique): Occurrence[] =>
  Array.from({ length: Math.min(max, mots.length - i) }, (_, n) => i + n + 1).flatMap((j) => {
    const cle = mots.slice(i, j).map((m) => m.racine).join(" ")
    const terme = termes.get(cle)
    return terme ? [{ i, j, cle, ...terme }] : []
  })
const couverte = (o: Occurrence, x: Occurrence) => x.couvre && x.i <= o.i && x.j >= o.j && x.j - x.i > o.j - o.i
const occurrences = (mots: Mot[], lexique: Lexique) => mots.flatMap((_, i) => expressionsEn(mots, i, lexique)).filter((o, _, os) => !os.some((x) => couverte(o, x)))

// « sans », « sans aucune trace de »… juste avant le mot ; ce qui précède est capturé
const NEGATION = /^(|.* )(?:sans|ni|without)(?: aucune?)?(?: traces?)?(?: de?)?$/
// « aussi bon sans », « possible sans », « pas sans », « avec ou sans » : la recette en contient d'habitude
const DOUTE = /(?:^| )(?:pas|non|jamais|rien|plus|moins|que|presque|quasi|quasiment|meme|aussi|peut|possible|variante|bon|bonne|meilleur|meilleure|not)(?: \S+){0,2} $|(?:^| )(?:avec|with) (?:ou|et|or) $/
// « sans cacahuètes entières », « sans beurre au début », « sans noix pour Lina » : une suite restreint la négation, sauf celles-ci
const SUITE = /^(?:$|(?:et|ni|mais|avec|and|but) )/
const FREE = /^free (?!range|of )/

const phrase = (mots: Mot[]) => mots.map((m) => m.mot).join(" ")
const sansClair = (avant: string) => (DOUTE.test(avant) ? -1 : avant.split(" ").length - 1)
const sansAvant = (mots: Mot[]) => {
  const m = NEGATION.exec(phrase(mots))
  return m ? sansClair(m[1]) : -1
}

// Où commence la négation qui porte clairement sur cette mention ; -1 : la recette contient peut-être l'aliment
function negation(mots: Mot[], o: Occurrence, fin: string): number {
  const apres = `${phrase(mots.slice(o.j))} ${fin}`.trimStart()
  if (FREE.test(apres)) return o.j
  return SUITE.test(apres) ? sansAvant(mots.slice(0, o.i)) : -1
}

const generiques = Object.fromEntries(ALLERGENES.map((a) => [a, new Set(GENERIQUES[a].map(cleDe))])) as Record<Allergene, Set<string>>
// une céréale à gluten reste une céréale à gluten, quoi qu'en dise la suite
const CEREALES = /\b(ble|orge|seigle|epeautre|avoine|froment|malt)\b/

// Une proposition, sans ponctuation : ni une expression ni une négation ne passent une virgule ; fin : « ? » quand une question ou une parenthèse la suit et peut la nuancer
function lireProposition(texte: string, fin: string, lexique: Lexique): Mention[] {
  const mots = motsDe(texte)
  const os = occurrences(mots, lexique).map((o) => ({ ...o, nie: negation(mots, o, fin) }))
  // « pain sans gluten », « pad thaï sans arachides » : la négation du nom de l'allergène vaut pour le produit qui la précède
  const nieApres = (o: Occurrence, a: Allergene) => os.some((n) => n.nie === o.j && generiques[a].has(n.cle))
  const garanti = (o: Occurrence, a: Allergene) => nieApres(o, a) && !generiques[a].has(o.cle) && !CEREALES.test(o.cle)
  return os
    .filter((o) => o.nie < 0)
    .flatMap((o) => [...o.allergenes].filter((a) => !garanti(o, a)).map((allergene) => ({ allergene, mot: texte.slice(mots[o.i].debut, mots[o.j - 1].fin), cle: o.cle })))
}

// « pâté » et « pâte » ne diffèrent que par l'accent, que la recherche ignore ; césures et espaces invisibles ne cachent pas un mot
const nettoyer = (brut: string) => brut.normalize("NFC").replace(/[\u00ad\u200b-\u200d\u2060\ufeff]/g, "").replace(/(?<!\p{L})(p[âa]t)é(s?)(?!\p{L})/giu, "$1 $2").replace(/\p{Extended_Pictographic}/gu, (e) => (EMOJIS[e] ? ` ; ${EMOJIS[e]} ; ` : e))
const COUPE = /((?:[^\p{L}\p{N}\s'’-]|\s-\s|\n)+)/u

const lire = (brut: string, lexique: Lexique): Mention[] =>
  // propositions aux rangs pairs, ce qui les sépare aux rangs impairs
  nettoyer(brut).split(COUPE).flatMap((texte, n, tout) => (n % 2 ? [] : lireProposition(texte, /^[(?]/.test(tout[n + 1]) ? "?" : "", lexique)))

// Les allergènes qu'un texte nomme, avec le mot tel qu'écrit ; les mêmes textes sont relus à chaque écran
export function allergenesDuTexte(texte: string, cat: Catalog): Mention[] {
  const lexique = lexiqueDe(cat)
  const connu = lexique.lus.get(texte)
  if (connu) return connu
  if (lexique.lus.size >= LUS_MAX) lexique.lus.clear()
  const lu = lire(texte, lexique)
  lexique.lus.set(texte, lu)
  return lu
}

const verifie = (cat: Catalog, nom: string) => {
  const found = lookup(cat, nom)
  return !!found && !found[1].appris
}

// Les textes d'une recette et où ils sont ; le nom d'un ingrédient ne compte que si le catalogue vérifié ne dit pas déjà ses allergènes
function textesDe(r: RecetteLue, cat: Catalog): [Texte, string][] {
  const champs: [Texte, string | undefined][] = [
    [lieux.nom(), r.nom],
    [lieux.description(), r.description],
    [lieux.cuisine(), r.cuisine],
    ...r.ingredients.filter((l) => !verifie(cat, l.nom)).map((l): [Texte, string] => [lieux.ingredients(), l.nom]),
    ...(r.etapes ?? []).map((e, i): [Texte, string] => [lieux.etape(i + 1), [e.titre, e.texte].filter(Boolean).join("\n")]),
    [lieux.jourJ(), r.jour_j],
    [lieux.rangement(), r.rangement],
  ]
  return champs.flatMap(([ou, texte]) => (texte ? [[ou, texte]] : []))
}

// les noms d'articles qui désignent ici ce qu'on fait d'un ingrédient de la recette
const faitsMaison = (r: RecetteLue, cat: Catalog) => {
  const siens = new Set(r.ingredients.flatMap((l) => lookup(cat, l.nom)?.[0] ?? []))
  return new Set(FAITS_MAISON.filter((f) => f.ingredients.some((x) => siens.has(x))).flatMap((f) => f.termes.map(cleDe)))
}

export type MentionRecette = { allergene: Allergene; mot: string; ou: Texte[] }

// Chaque allergène que les textes d'une recette nomment : le mot, et tous les endroits à corriger
export function allergenesDesTextes(r: RecetteLue, cat: Catalog): MentionRecette[] {
  const faits = faitsMaison(r, cat)
  const mentions = textesDe(r, cat).flatMap(([ou, texte]) => allergenesDuTexte(texte, cat).map((x) => ({ ...x, ou })))
  return [...Map.groupBy(mentions.filter((x) => !faits.has(x.cle)), (x) => `${x.allergene}|${x.cle}`).values()].map((xs) => ({
    allergene: xs[0].allergene,
    mot: xs[0].mot,
    ou: [...new Map(xs.map((x) => [x.ou.fr, x.ou])).values()],
  }))
}

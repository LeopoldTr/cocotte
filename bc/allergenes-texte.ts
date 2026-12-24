import { cleDe, lexiqueDe, memo, motsDe, occurrences } from "./allergenes-lexique.ts"
import type { Lexique, Occurrence } from "./allergenes-lexique.ts"
import { EMOJIS, FAITS_MAISON } from "./allergenes-mots.ts"
import { contexteDe, excuse, niees } from "./allergenes-negation.ts"
import type { Contexte, Excuse } from "./allergenes-negation.ts"
import { autreVersion } from "./allergenes-version.ts"
import { lookup } from "./catalogue.ts"
import { lieux } from "./messages/regimes.ts"
import type { Texte } from "./messages.ts"
import type { Allergene, Catalog, Line } from "./types.ts"

// Un allergène écrit dans un texte de la recette sans figurer dans ses ingrédients. Dans le doute, il compte : seules quelques négations sans ambiguïté l'écartent (allergenes-negation.ts).

// Une recette telle qu'on la lit : tous ses textes comptent, d'où qu'elle vienne (base, assistant, menu validé)
export type RecetteLue = { ingredients: Line[]; nom?: string; description?: string; cuisine?: string; etapes?: { texte: string; titre?: string }[]; jour_j?: string; rangement?: string }

// excuse : « repris » pour « les pâtes » tout court, qui peuvent être celles que le nom de la recette dit sans gluten
type Mention = { allergene: Allergene; mot: string; cle: string; excuse?: Excuse }
// double : le texte laisse entendre une seconde version pour d'autres personnes
type Lecture = { mentions: Mention[]; sansGluten: string[]; double: boolean }

// Une proposition, sans ponctuation : ni une expression ni une négation ne passent une virgule
function lireProposition(texte: string, ctx: Contexte, nie: boolean, lexique: Lexique): Mention[] {
  const mots = motsDe(texte, lexique)
  const os = occurrences(mots, lexique)
  const p = { mots, ctx, ns: niees(mots, os, ctx), nie }
  return os.flatMap((o) => [...o.allergenes].map((allergene) => ({ allergene, mot: texte.slice(mots[o.i].debut, mots[o.j - 1].fin), cle: o.cle, excuse: excuse(p, o, allergene) })))
}

// « pâté » et « pâte » ne diffèrent que par l'accent, que la recherche ignore ; césures, espaces invisibles et tirets longs ne cachent pas un mot, ni le point de « St. Nectaire »
const nettoyer = (brut: string) => brut.normalize("NFC").replace(/[\u00ad\u200b-\u200d\u2060\ufeff]/g, "").replace(/(?<=\p{L})[\u2010-\u2015](?=\p{L})/gu, "-").replace(/(?<!\p{L})(ste?)\.\s*(?=\p{L})/giu, "$1 ").replace(/(?<!\p{L})(p[âa]t)é(s?)(?!\p{L})/giu, "$1 $2").replace(/\p{Extended_Pictographic}/gu, (e) => (EMOJIS[e] ? ` ; ${EMOJIS[e]} ; ` : e))
const COUPE = /(?:[^\p{L}\p{N}\s'’-]|\s-\s|\n)+/u
const PHRASE = /(?:[.!?…]+(?=\s|$)|\n)+/u

// contexte : ce que le texte permet de croire ; allergenes-annule.ts le force pour savoir ce qui serait cru sans la phrase en cause
export const contexteLu = (brut: string, lexique: Lexique): Contexte => contexteDe(nettoyer(brut), motsDe(nettoyer(brut), lexique), lexique)
export function lire(brut: string, lexique: Lexique, ctx = contexteLu(brut, lexique)): Lecture {
  const texte = nettoyer(brut)
  const lues = texte.split(PHRASE).flatMap((phrase) => phrase.split(COUPE).flatMap((p) => lireProposition(p, ctx, /gluten/i.test(phrase), lexique)))
  return { mentions: lues, double: autreVersion(texte, texte.split(COUPE), lexique), sansGluten: lues.filter((x) => x.allergene === "gluten" && x.excuse === "garanti").map((x) => x.cle) }
}

const lus = new WeakMap<Lexique, Map<string, Lecture>>()
// les mêmes textes sont relus à chaque écran
function lectureDe(texte: string, cat: Catalog): Lecture {
  const lexique = lexiqueDe(cat)
  const connus = lus.get(lexique) ?? new Map<string, Lecture>()
  lus.set(lexique, connus)
  return memo(connus, texte, () => lire(texte, lexique))
}

// ce que le texte seul n'excuse pas : « repris » attend de savoir ce que dit le nom de la recette
const RESTENT = new Set<Excuse | undefined>([undefined, "repris"])
// Les allergènes qu'un texte nomme, avec le mot tel qu'écrit
export const allergenesDuTexte = (texte: string, cat: Catalog): Mention[] => lectureDe(texte, cat).mentions.filter((x) => RESTENT.has(x.excuse))

const verifie = (cat: Catalog, nom: string) => {
  const found = lookup(cat, nom)
  return !!found && !found[1].appris
}

// Les textes d'une recette et où ils sont ; le nom d'un ingrédient ne compte que si le catalogue vérifié ne dit pas déjà ses allergènes
export function textesDe(r: RecetteLue, cat: Catalog): [Texte, string][] {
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

export type MentionRecette = { allergene: Allergene; mot: string; cle: string; ou: Texte[] }

// Chaque allergène que les textes d'une recette nomment : le mot, et tous les endroits à corriger
export function allergenesDesTextes(r: RecetteLue, cat: Catalog): MentionRecette[] {
  const faits = faitsMaison(r, cat)
  const sansGluten = new Set(lectureDe(r.nom ?? "", cat).sansGluten)
  const promis = (x: Mention) => x.allergene === "gluten" && sansGluten.has(x.cle)
  const lus = textesDe(r, cat).map(([ou, texte]) => ({ ou, ...lectureDe(texte, cat) }))
  // une seconde version, où qu'elle soit dite, retire toutes les excuses de la recette
  const double = lus.some((l) => l.double)
  const excusee = (x: Mention) => !double && (x.excuse === "repris" ? promis(x) : !!x.excuse)
  const mentions = lus.flatMap(({ ou, mentions }) => mentions.map((x) => ({ ...x, ou })))
  return [...Map.groupBy(mentions.filter((x) => !faits.has(x.cle) && !excusee(x)), (x) => `${x.allergene}|${x.cle}`).values()].map((xs) => ({
    allergene: xs[0].allergene,
    mot: xs[0].mot,
    cle: xs[0].cle,
    ou: [...new Map(xs.map((x) => [x.ou.fr, x.ou])).values()],
  }))
}

import { cleDe, lexiqueDe, memo, motsDe, occurrences } from "./allergenes-lexique.ts"
import type { Lexique, Occurrence } from "./allergenes-lexique.ts"
import { EMOJIS, FAITS_MAISON } from "./allergenes-mots.ts"
import { contexteDe, garanti, niees, repris } from "./allergenes-negation.ts"
import type { Contexte } from "./allergenes-negation.ts"
import { lookup } from "./catalogue.ts"
import { lieux } from "./messages/regimes.ts"
import type { Texte } from "./messages.ts"
import type { Allergene, Catalog, Line } from "./types.ts"

// Un allergène écrit dans un texte de la recette sans figurer dans ses ingrédients. Dans le doute, il compte : seules quelques négations sans ambiguïté l'écartent (allergenes-negation.ts).

// Une recette telle qu'on la lit : tous ses textes comptent, d'où qu'elle vienne (base, assistant, menu validé)
export type RecetteLue = { ingredients: Line[]; nom?: string; description?: string; cuisine?: string; etapes?: { texte: string; titre?: string }[]; jour_j?: string; rangement?: string }

// repris : « les pâtes » tout court, qui peuvent être celles que le nom de la recette dit sans gluten
type Mention = { allergene: Allergene; mot: string; cle: string; repris: boolean }
type Lecture = { mentions: Mention[]; sansGluten: string[] }

// Une proposition, sans ponctuation : ni une expression ni une négation ne passent une virgule
function lireProposition(texte: string, ctx: Contexte, nie: boolean, lexique: Lexique): Lecture {
  const mots = motsDe(texte, lexique)
  const os = occurrences(mots, lexique)
  const ns = niees(mots, os, ctx)
  const mentionsDe = (o: Occurrence) => {
    const mot = texte.slice(mots[o.i].debut, mots[o.j - 1].fin)
    return [...o.allergenes].filter((a) => !garanti(mots, o, a, ns)).map((allergene) => ({ allergene, mot, cle: o.cle, repris: !nie && repris(mots, o) }))
  }
  return { mentions: os.filter((o) => !ns.some((n) => n.o === o)).flatMap(mentionsDe), sansGluten: os.filter((o) => o.allergenes.has("gluten") && garanti(mots, o, "gluten", ns)).map((o) => o.cle) }
}

// « pâté » et « pâte » ne diffèrent que par l'accent, que la recherche ignore ; césures, espaces invisibles et tirets longs ne cachent pas un mot
const nettoyer = (brut: string) => brut.normalize("NFC").replace(/[\u00ad\u200b-\u200d\u2060\ufeff]/g, "").replace(/(?<=\p{L})[\u2010-\u2015](?=\p{L})/gu, "-").replace(/(?<!\p{L})(p[âa]t)é(s?)(?!\p{L})/giu, "$1 $2").replace(/\p{Extended_Pictographic}/gu, (e) => (EMOJIS[e] ? ` ; ${EMOJIS[e]} ; ` : e))
const COUPE = /(?:[^\p{L}\p{N}\s'’-]|\s-\s|\n)+/u
const PHRASE = /(?:[.!?…]+(?=\s|$)|\n)+/u

// nie : la phrase dit déjà « sans gluten », ce qui distingue ses autres mots
function lire(brut: string, lexique: Lexique): Lecture {
  const texte = nettoyer(brut)
  const ctx = contexteDe(texte, motsDe(texte, lexique), lexique)
  const lectures = texte.split(PHRASE).flatMap((phrase) => {
    const nie = /gluten/i.test(phrase)
    return phrase.split(COUPE).map((p) => lireProposition(p, ctx, nie, lexique))
  })
  return { mentions: lectures.flatMap((l) => l.mentions), sansGluten: lectures.flatMap((l) => l.sansGluten) }
}

const lus = new WeakMap<Lexique, Map<string, Lecture>>()
// les mêmes textes sont relus à chaque écran
function lectureDe(texte: string, cat: Catalog): Lecture {
  const lexique = lexiqueDe(cat)
  const connus = lus.get(lexique) ?? new Map<string, Lecture>()
  lus.set(lexique, connus)
  return memo(connus, texte, () => lire(texte, lexique))
}

// Les allergènes qu'un texte nomme, avec le mot tel qu'écrit
export const allergenesDuTexte = (texte: string, cat: Catalog): Mention[] => lectureDe(texte, cat).mentions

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
  const sansGluten = new Set(lectureDe(r.nom ?? "", cat).sansGluten)
  const promis = (x: Mention) => x.allergene === "gluten" && x.repris && sansGluten.has(x.cle)
  const mentions = textesDe(r, cat).flatMap(([ou, texte]) => allergenesDuTexte(texte, cat).map((x) => ({ ...x, ou })))
  return [...Map.groupBy(mentions.filter((x) => !faits.has(x.cle) && !promis(x)), (x) => `${x.allergene}|${x.cle}`).values()].map((xs) => ({
    allergene: xs[0].allergene,
    mot: xs[0].mot,
    ou: [...new Map(xs.map((x) => [x.ou.fr, x.ou])).values()],
  }))
}

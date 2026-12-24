import { lexiqueDe } from "./allergenes-lexique.ts"
import type { Lexique } from "./allergenes-lexique.ts"
import type { Contexte } from "./allergenes-negation.ts"
import { contexteLu, lire, textesDe } from "./allergenes-texte.ts"
import type { MentionRecette, RecetteLue } from "./allergenes-texte.ts"
import type { Texte } from "./messages.ts"
import type { Catalog } from "./types.ts"

// Pour le message seulement : la recette dit « sans … » et ce n'est pas cru. Quelle phrase l'empêche, et où ? Rien ici ne bloque ni ne débloque (allergenes-texte.ts).

type Lu = { ou: Texte; texte: string }
type Annulation = { phrase: string; ou: Texte }
type Forme = keyof Contexte
// ce qui serait cru si chaque mot du texte était connu : une étiquette d'abord, sinon une liste d'aliments
const FORMES: [Forme, Contexte][] = [["etiquette", { etiquette: true, liste: false }], ["liste", { etiquette: true, liste: true }]]

const phrasesDe = (texte: string) => texte.split(/(?<=[.!?…])\s+|\n+/).map((x) => x.trim()).filter(Boolean)
const citee = (phrase: string) => phrase.replace(/[\s.…]+$/, "")
// les phrases qui remplissent la condition ; aucune à elle seule : le texte entier
function phrasesOu({ ou, texte }: Lu, condition: (phrase: string) => boolean): Annulation[] {
  const trouvees = phrasesDe(texte).filter(condition)
  return (trouvees.length ? trouvees : [texte.trim()]).map((phrase) => ({ phrase: citee(phrase), ou }))
}

const memeMot = (x: { allergene: string; cle: string }, m: MentionRecette) => x.allergene === m.allergene && x.cle === m.cle
const secondes = (lus: Lu[], lexique: Lexique) => lus.filter((l) => lire(l.texte, lexique).double).flatMap((l) => phrasesOu(l, (p) => lire(p, lexique).double))
const freins = (l: Lu, forme: Forme, lexique: Lexique) => (contexteLu(l.texte, lexique)[forme] ? [] : phrasesOu(l, (p) => !contexteLu(p, lexique)[forme]))

// le nom promet ce mot sans gluten : la phrase qui le reprend, et ce qui empêche de croire le nom
function parLeNom(l: Lu, nom: Lu, m: MentionRecette, lexique: Lexique): Annulation[] | undefined {
  if (m.allergene !== "gluten" || !lire(nom.texte, lexique, FORMES[0][1]).sansGluten.includes(m.cle)) return undefined
  const reprise = lire(l.texte, lexique, FORMES[0][1]).mentions.filter((x) => memeMot(x, m)).every((x) => x.excuse)
  return [...freins(nom, "etiquette", lexique), ...(reprise ? freins(l, "etiquette", lexique) : phrasesOu(l, (p) => lire(p, lexique, FORMES[0][1]).mentions.some((x) => memeMot(x, m) && !x.excuse)))]
}

// ce qui empêche de croire le « sans … » de ce texte ; undefined : il n'en dit pas, l'aliment y est vraiment nommé
function parLeTexte(l: Lu, m: MentionRecette, lexique: Lexique): Annulation[] | undefined {
  const forme = FORMES.find(([, ctx]) => lire(l.texte, lexique, ctx).mentions.filter((x) => memeMot(x, m)).every((x) => x.excuse && x.excuse !== "repris"))
  return forme && freins(l, forme[0], lexique)
}

// Les phrases à montrer quand un « sans … » n'est pas cru ; vide quand l'aliment est nommé pour de bon quelque part
export function annulations(r: RecetteLue, m: MentionRecette, cat: Catalog): Annulation[] {
  const lexique = lexiqueDe(cat)
  const lus = textesDe(r, cat).map(([ou, texte]) => ({ ou, texte }))
  const nommes = lus.filter((l) => lire(l.texte, lexique).mentions.some((x) => memeMot(x, m)))
  const causes = nommes.map((l) => parLeTexte(l, m, lexique) ?? parLeNom(l, { ou: lus[0].ou, texte: r.nom ?? "" }, m, lexique))
  if (causes.some((c) => !c)) return []
  return [...new Map([...secondes(lus, lexique), ...causes.flatMap((c) => c ?? [])].map((a) => [`${a.ou.fr}|${a.phrase}`, a])).values()]
}

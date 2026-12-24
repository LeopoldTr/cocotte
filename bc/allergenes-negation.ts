import { ETIQUETTES, GENERIQUES, PLATS_SANS } from "./allergenes-mots.ts"
import { cleDe, normDe, racine } from "./allergenes-lexique.ts"
import type { Lexique, Mot, Occurrence } from "./allergenes-lexique.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene } from "./types.ts"

// Un allergène nié compte quand même, sauf dans deux formes fermées. On n'y ajoute pas de tournure sans pouvoir dire pourquoi elle est sûre :
// - une étiquette (« sans gluten », « sans lactose ») : personne n'ajoute « du gluten » à la fin, le mot ne sert qu'à le nier ;
// - une liste d'aliments « sans » l'allergène (« Nouilles sautées sans cacahuètes ») : tout le texte n'a que des mots d'aliments, donc ni verbe, ni pronom, ni réserve qui remettrait l'aliment deux phrases plus loin.

const joint = (mots: Mot[]) => mots.map((m) => m.mot).join(" ")

// ce qui retourne ou restreint une négation : double négation, exception, option
const DOUTE = /\b(pas|non|jamais|guere|rien|nullement|aucunement|presque|quasi|quasiment|enfin|impossible|difficile|inconcevable|dommage|fade|sauf|hormis|excepte|except|option\w*|facultati\w*|variante|existe|exists|aussi|also|available|possible|peut|peuvent|pouvez|pourra|si|if|can|may|not|never|no|t|hardly|barely|almost|nearly|far from|anything but|unless|loin|remplac\w*|adapt\w*)\b|\bn est\b|\b(avec|with) (ou|et|or|and) (sans|without)\b|\b(sans|without) \S+ (et|and) (avec|with)\b|\b(sans|without) \S+ (ou|or)\b/
// la phrase d'après qui se reprend : « Sans gluten ! Enfin presque »
const REPRISE = /^(enfin|presque|sauf|non|ou|mais|no|not|or|but|well)\b/

// les mots qui relient des aliments ou disent leur cuisson ; les noms du catalogue et des allergènes s'y ajoutent
const LIENS = new Set(
  `a au aux d de des du l la le les un une et en avec sans ni aucun aucune trace and with without no any free the of plat recette salade soupe bol poelee saute sautee cuit cuite grille grillee roti rotie mijote mijotee croquant croquante simple rapide frais fraiche cremeux cremeuse leger legere fondant fondante parfume parfumee epice epicee savoureux savoureuse maison facon vegetarien vegetarienne vegetalien vegan
  thai chinois chinoise indien indienne japonais japonaise italien italienne gateau dessert biscuit legume fruit noodle rice chicken salad soup dish recipe pad homemade`.split(/\s+/).map(racine),
)
// des mots de noms du catalogue qui ne sont pas des aliments (« huile neutre pour friture », « demi-écrémé »)
const PAS_ALIMENTS = new Set("non pour tout demi nouveau pret cuire mijoter lever jeune complet".split(" "))

// Ce que la phrase et le texte autour permettent de croire ; nie : la phrase dit déjà « sans gluten », ce qui distingue ses autres mots
export type Contexte = { etiquette: boolean; liste: boolean; nie: boolean }
const nomDAliment = (r: string, { mots }: Lexique) => mots.has(r) && !PAS_ALIMENTS.has(r)
const estAliment = (m: Mot, lexique: Lexique) => LIENS.has(m.racine) || nomDAliment(m.racine, lexique)
const sansReserve = (phrase: Mot[], fin: string, suivante: string) => !fin.includes("?") && !DOUTE.test(joint(phrase)) && !REPRISE.test(normDe(suivante))

export function contexteDe(phrase: Mot[], fin: string, suivante: string, texte: Mot[], lexique: Lexique): Contexte {
  const etiquette = sansReserve(phrase, fin, suivante)
  return { etiquette, liste: etiquette && texte.every((m) => estAliment(m, lexique)), nie: phrase.some((m) => m.racine === "gluten") }
}

const NEGATION = /^(|.* )(?:sans|ni|without)(?: aucune?| any)?(?: traces?)?(?: de?| of)?$/
const FREE = /^free(?: (?!range|of|from|to|or)|$)/
// « sans cacahuètes entières », « sans beurre au début » : une suite restreint la négation
const SUITE = /^(?:$|(?:et|ni|sans|avec|and|without|with) )/

// Les mots que la négation occupe, de i à j 
export type Niee = { o: Occurrence; i: number; j: number }
const etiquettes = new Set(ETIQUETTES.map(cleDe))
const complete = (o: Occurrence, apres: string) => etiquettes.has(o.cle) || SUITE.test(apres)
function negation(mots: Mot[], o: Occurrence): Niee[] {
  const apres = joint(mots.slice(o.j))
  if (FREE.test(apres)) return [{ o, i: o.i, j: o.j + 1 }]
  const m = NEGATION.exec(joint(mots.slice(0, o.i)))
  return m && complete(o, apres) ? [{ o, i: m[1].split(" ").length - 1, j: o.j }] : []
}

const croyable = (o: Occurrence, ctx: Contexte) => ctx.liste || (ctx.etiquette && etiquettes.has(o.cle))
export const niees = (mots: Mot[], os: Occurrence[], ctx: Contexte): Niee[] => os.filter((o) => croyable(o, ctx)).flatMap((o) => negation(mots, o))

const generiques = Object.fromEntries(ALLERGENES.map((a) => [a, new Set(GENERIQUES[a].map(cleDe))])) as Record<Allergene, Set<string>>
const plats = new Set(PLATS_SANS.map(cleDe))
// une céréale à gluten reste une céréale à gluten, quoi qu'en dise la suite
const CEREALES = /\b(gluten|ble|orge|seigle|epeautre|avoine|froment|malt|durum|wheat|barley|rye|spelt)\b/
const niable = (o: Occurrence, a: Allergene) => (a === "gluten" ? !CEREALES.test(o.cle) : plats.has(o.cle))
const ENTRE = /^(?:(?:frais|fraiches?|maison|courtes?|longues?|cuite?s?|grillee?s?|fresh) ?)?$/

// « pain sans gluten », « pad thaï sans cacahuètes », « gluten-free pasta » : la négation du nom de l'allergène vaut pour le produit qu'elle touche
const tientA = (mots: Mot[], i: number, j: number) => i <= j && ENTRE.test(joint(mots.slice(i, j)))
const touche = (mots: Mot[], o: Occurrence, n: Niee) => tientA(mots, o.j, n.i) || (n.j > n.o.j && tientA(mots, n.j, o.i))
export const garanti = (mots: Mot[], o: Occurrence, a: Allergene, ns: Niee[]) => niable(o, a) && ns.some((n) => generiques[a].has(n.o.cle) && touche(mots, o, n))

// « Mélanger les pâtes et la sauce » : le même produit repris tel quel, avec son article et sans rien qui le qualifie (« les pâtes normales » en serait un autre)
const ARTICLE = /(?:^| )(?:le|la|les|l|the)$/
const REPRIS = /^(?:$|(?:et|dans|avec|au|aux|a|al|puis|pendant|and|in|with|until) )/
export const repris = (mots: Mot[], o: Occurrence) => ARTICLE.test(joint(mots.slice(0, o.i))) && REPRIS.test(`${joint(mots.slice(o.j))} `.trimStart())

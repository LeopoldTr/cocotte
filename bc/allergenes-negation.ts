import { ETIQUETTES, GENERIQUES, PLATS_SANS } from "./allergenes-mots.ts"
import { CUISINE } from "./allergenes-cuisine.ts"
import { cleDe, racine } from "./allergenes-lexique.ts"
import type { Lexique, Mot, Occurrence } from "./allergenes-lexique.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene } from "./types.ts"

// Un allergène nié compte quand même, sauf dans deux formes fermées, où chaque mot du texte doit être connu : un mot qu'on ne connaît pas (« classiques », « préférence », « Lina ») peut remettre l'aliment pour quelqu'un d'autre.
// - une étiquette (« sans gluten », « sans lactose »), dans un texte qui n'a que des aliments et des gestes de cuisine (allergenes-cuisine.ts) : personne n'ajoute « du gluten » ensuite, les gestes ne la retournent pas ;
// - une liste d'aliments « sans » l'allergène (« Nouilles sautées sans cacahuètes ») : que des aliments, donc ni verbe ni pronom qui remettrait l'aliment deux phrases plus loin.

const joint = (mots: Mot[]) => mots.map((m) => m.mot).join(" ")

// des mots tous connus, mais qui laissent le choix ou affaiblissent la promesse : « avec ou sans », « sans gluten ou avec », « au choix », « sans gluten ajouté »
const CHOIX = /\bau choix\b|\b(sans|without) \S+ ajoute|\b(avec|with) (ou|et|or|and) (sans|without)\b|\b(sans|without) \S+ (ou|et|or|and) (avec|with)\b|\b(sans|without) \S+ (ou|or)\b/

const ensemble = (s: string) => new Set(s.trim().split(/\s+/).map(racine))
// les mots qui relient des aliments ou disent leur cuisson ; les noms du catalogue et des allergènes s'y ajoutent
const LIENS = ensemble(`
  a au aux d de des du l la le les un une et en avec sans ni aucun aucune trace and with without any free the of plat recette salade soupe bol poelee saute sautee cuit cuite grille grillee roti rotie mijote mijotee croquant croquante simple rapide frais fraiche cremeux cremeuse leger legere
  fondant fondante parfume parfumee epice epicee savoureux savoureuse maison facon tout simplement vegetarien vegetarienne vegetalien vegan thai chinois chinoise indien indienne japonais japonaise italien italienne tandoori gateau dessert biscuit legume fruit noodle rice chicken salad soup dish recipe pad homemade`)
export const GESTES = ensemble(CUISINE)
// des mots de noms du catalogue ou d'allergènes qui ne sont pas des aliments (« huile neutre pour friture », « demi-écrémé »), ou qui en distinguent deux (« pâtes complètes »)
const PAS_ALIMENTS = ensemble("non pour demi half nouveau ancienne nature pret cuire mijoter lever jeune complet complete entier entiere premier dernier qui or comme manque obtenir monter battre")

// Ce que tout le texte permet de croire
export type Contexte = { etiquette: boolean; liste: boolean }
const nomDAliment = (r: string, { mots }: Lexique) => mots.has(r) && !PAS_ALIMENTS.has(r)
const estAliment = (m: Mot, lexique: Lexique) => LIENS.has(m.racine) || nomDAliment(m.racine, lexique)
const estCuisine = (m: Mot, lexique: Lexique) => /^\d+$/.test(m.mot) || GESTES.has(racine(m.mot)) || estAliment(m, lexique)

export function contexteDe(texte: string, mots: Mot[], lexique: Lexique): Contexte {
  const net = !texte.includes("?") && !CHOIX.test(joint(mots))
  return { etiquette: net && mots.every((m) => estCuisine(m, lexique)), liste: net && mots.every((m) => estAliment(m, lexique)) }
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
const CEREALES = /\b(gluten|ble|orge|seigle|epeautre|avoine|froment|malt|kamut|triticale|boulgour|boulghour|bulgur|bulgour|freekeh|frik|farro|engrain|amidonnier|einkorn|emmer|durum|wheat|barley|rye|spelt)\b/
const niable = (o: Occurrence, a: Allergene) => (a === "gluten" ? !CEREALES.test(o.cle) : plats.has(o.cle))
const ENTRE = /^(?:(?:frais|fraiches?|maison|courtes?|longues?|cuite?s?|grillee?s?|fresh) ?)?$/

// « pain sans gluten », « pad thaï sans cacahuètes », « gluten-free pasta » : la négation du nom de l'allergène vaut pour le produit qu'elle touche
const tientA = (mots: Mot[], i: number, j: number) => i <= j && ENTRE.test(joint(mots.slice(i, j)))
const touche = (mots: Mot[], o: Occurrence, n: Niee) => tientA(mots, o.j, n.i) || (n.j > n.o.j && tientA(mots, n.j, o.i))
const garanti = (mots: Mot[], o: Occurrence, a: Allergene, ns: Niee[]) => niable(o, a) && ns.some((n) => generiques[a].has(n.o.cle) && touche(mots, o, n))

// « Mélanger les pâtes et la sauce » : le même produit repris tel quel, avec son article et sans rien qui le qualifie (« les pâtes normales » en serait un autre)
const ARTICLE = /(?:^| )(?:le|la|les|l|the)$/
const REPRIS = /^(?:$|(?:et|dans|avec|au|aux|a|al|puis|pendant|and|in|with|until) )/
const repris = (mots: Mot[], o: Occurrence) => ARTICLE.test(joint(mots.slice(0, o.i))) && REPRIS.test(`${joint(mots.slice(o.j))} `.trimStart())

// nie : la phrase dit déjà « sans gluten », ce qui distingue ses autres mots
export type Proposition = { mots: Mot[]; ctx: Contexte; ns: Niee[]; nie: boolean }
const EXCUSES = {
  nie: ({ ns }: Proposition, o: Occurrence) => ns.some((n) => n.o === o),
  garanti: ({ mots, ns }: Proposition, o: Occurrence, a: Allergene) => garanti(mots, o, a, ns),
  repris: ({ mots, nie }: Proposition, o: Occurrence) => !nie && repris(mots, o),
}
export type Excuse = keyof typeof EXCUSES
// La seule façon d'écarter un allergène nommé. Rien ne s'excuse dans un texte où un mot est inconnu, ni par la négation du texte, ni par la reprise d'un aliment que le nom de la recette dit sans gluten :
// « Cuire les pâtes, puis les classiques pour les autres ». Une nouvelle excuse s'ajoute à EXCUSES, donc derrière cette règle.
export function excuse(p: Proposition, o: Occurrence, a: Allergene): Excuse | undefined {
  if (!p.ctx.etiquette) return undefined
  return (Object.keys(EXCUSES) as Excuse[]).find((e) => EXCUSES[e](p, o, a))
}

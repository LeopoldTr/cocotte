import { motsDe, occurrences, racine } from "./allergenes-lexique.ts"
import type { Lexique, Mot } from "./allergenes-lexique.ts"
import { GESTES } from "./allergenes-negation.ts"

// Une recette qui laisse entendre une seconde version pour d'autres personnes : « Cuire les pâtes » puis, plus loin, « Cuire les classiques pour les autres ».
// L'allergie vaut pour toute la session : un seul indice dans un seul texte, et plus aucun « sans … » de la recette ne se croit (allergenes-texte.ts).
// Dans le doute l'indice compte ; ne s'écartent que des tours de cuisine courants (« les autres ingrédients », « un grand classique »).

// ce qui suit « autres » quand il ne parle que de cuisine
const CHOSES = "ingredients|legumes|epices|aromates|herbes|elements|produits|fruits|morceaux|tranches|boulettes|feuilles|couches|plats|recettes|preparations|repas|jours|boites|portions|spices|vegetables|dishes|meals|pieces"
const GROUPE = "famille|tablee|table|maison|maisonnee|foyer|groupe|gens|convives|invites|membres|mangeurs|enfants|adultes"

const INDICES = [
  // d'autres produits : les pâtes ordinaires
  "classiques(?! (?:de la|du) (?:cuisine|repertoire|bistrot))",
  "(?<!un |ce |grand |vrai |plat |recette |cuisine )classique",
  "classics|classic (?:pasta|noodles|bread|version|ones?)",
  "(?<!est |is )normal|(?<!temperature )normale|normales|normaux",
  "ordinaires?|habituel(?:le)?s?|standards?|regular|ordinary|usual",
  "(?:les|des) traditionnel(?:le)?s",
  // d'autres personnes
  `(?<!entre )autres(?! (?:${CHOSES})\\b)`,
  `autre (?:version|variante|personne|convive|membre|moitie de la (?:${GROUPE}))`,
  `reste (?:de |du |des )(?:la |notre |votre |sa |ma )?(?:${GROUPE})`,
  "celles? (?:pour|de|des|du|d)|celui (?:pour|de|des|du|d)|ceux",
  "(?:non|pas|non?t) (?:allergi|intoleran|c(?:o|oe)liaque|coeliac)[a-z]*",
  `the others|for others|other (?:people|guests|version)|every(?:one|body) else|rest of (?:the|your|our) (?:family|household|table|group|guests)`,
  // la part de quelqu'un, complétée au service
  "en r?ajout(?:e|es|er|ez|ent|ons|era|eront)",
  // une autre version
  "(?:version|variante) (?:avec|pour|originale|traditionnelle|de base)|(?:deux|seconde|deuxieme|2) versions?|version (?:with|for)",
]
// les lettres doublées s'oublient ici aussi : « normalles »
const simple = (s: string) => s.replace(/([a-z])\1+/g, "$1")
const INDICE = new RegExp(`\\b(?:${simple(INDICES.join("|"))})\\b`)

// « ajoutez-en » ; sans tiret, « ajouter en pluie » est un geste. « l'assiette de Léo »
const RESERVE = /(?<!\p{L})r?ajoute[rsz]?\s?-\s?en(?!\p{L})|(?<!\p{L})assiette d(?:e |['’])\s*\p{Lu}\p{Ll}+/iu

const aplatir = (texte: string) => simple(texte.toLowerCase().replace(/œ/g, "oe").normalize("NFD").replace(/\p{M}/gu, "").replace(/[.,;:!?…()\n]+/g, " , ").replace(/[^a-z0-9,]+/g, " "))

// « pour … » réserve toujours quelque chose à quelqu'un, sauf devant une de ces suites : un nombre de personnes ou de parts, une durée, un geste de cuisine, un aliment. Liste fermée : n'y ajoute pas de personnes, tout le reste compte déjà.
const ensemble = (s: string) => new Set(s.split(" ").map(racine))
const ARTICLES = ensemble("le la les l un une du de des d the a")
const NOMBRES = ensemble("deux trois quatre cinq six sept huit neuf dix douze two three four five six eight ten twelve")
const COMPTES = ensemble("personne portion part repas people person serving portion meal")
const DUREES = ensemble("seconde minute min heure h jour journee nuit semaine mois second hour day night week month")
const PREPARATIONS = ensemble("cuisson service sauce garniture marinade accompagnement preparation dressage friture finition")
const ACTIONS = new Set([...[...GESTES].filter((g) => /(?:er|ir|re)$/.test(g)), ...ensemble("obtenir epaissir serving cooking baking frying")])
const MENUS = ensemble("a au aux avec d de des du en et l la le les ou un une dans sur sans and the of with in or")
// des mots de cuisine qui désignent aussi quelqu'un : « les petits », « pour tous »
const QUELQU_UN = ensemble("petit petite grand grande gros grosse son sa ses ces tout toute ensemble doux douce")

const estNombre = (m?: Mot) => !!m && (/^\d+$/.test(m.mot) || NOMBRES.has(m.brut))
const estMesure = (m: Mot) => COMPTES.has(m.brut) || DUREES.has(m.brut)
const estGeste = (m: Mot) => GESTES.has(m.brut) && !QUELQU_UN.has(m.brut)
const neutre = (m: Mot) => [estNombre, estMesure, estGeste].some((f) => f(m)) || MENUS.has(m.brut)

// de quoi parle la suite de « pour », articles passés. Un aliment veut son article : « pour Madeleine » n'est pas « pour les madeleines »
const compte = (suite: Mot[]) => suite.filter((m) => !estNombre(m) && !MENUS.has(m.brut)).slice(0, 1).some(estMesure)
const nomme = (m: Mot, aliment: boolean) => aliment || DUREES.has(m.brut) || PREPARATIONS.has(m.brut)
function parleCuisine(suite: Mot[], n: number, aliments: Set<number>): boolean {
  if (estNombre(suite[n])) return compte(suite.slice(n))
  return n ? nomme(suite[n], aliments.has(n)) : ACTIONS.has(suite[n].brut)
}

// les places des mots qui forment un nom d'aliment entier
const alimentsDe = (mots: Mot[], lexique: Lexique) => new Set(occurrences(mots, lexique).flatMap((o) => Array.from({ length: o.j - o.i }, (_, k) => o.i + k)))
// tout doit être connu après la place n, jusqu'à la ponctuation : « pour la sauce de Léo » réserve
const connus = (mots: Mot[], n: number, aliments: Set<number>, texte: string) => mots.every((m, i) => i <= n || (!/^\p{Lu}\p{Ll}/u.test(texte.slice(m.debut, m.fin)) && (aliments.has(i) || neutre(m))))
function suiteFermee(suite: Mot[], texte: string, lexique: Lexique): boolean {
  const aliments = alimentsDe(suite, lexique)
  const n = suite.findIndex((m) => !ARTICLES.has(m.brut))
  return n >= 0 && parleCuisine(suite, n, aliments) && connus(suite, n, aliments, texte)
}
// « à part » suit la même liste : « Garder la sauce à part » dit quel aliment, « Des blanches à part » non
function partFermee(mots: Mot[], texte: string, lexique: Lexique): boolean {
  const aliments = alimentsDe(mots, lexique)
  return mots.some((m, i) => nomme(m, aliments.has(i)) && !DUREES.has(m.brut)) && connus(mots, 0, aliments, texte) && (aliments.has(0) || neutre(mots[0]))
}
function reserve(texte: string, lexique: Lexique): boolean {
  const mots = motsDe(texte, lexique)
  const pour = mots.some((m, i) => /^(?:pour|for)$/.test(m.mot) && !suiteFermee(mots.slice(i + 1), texte, lexique))
  return pour || (/ (?:a part|separement) /.test(` ${mots.map((m) => m.mot).join(" ")} `) && !partFermee(mots.filter((m) => !/^(?:part|separement)$/.test(m.mot)), texte, lexique))
}

// propositions : le texte coupé à la ponctuation
export const autreVersion = (texte: string, propositions: string[], lexique: Lexique): boolean => INDICE.test(aplatir(texte)) || RESERVE.test(texte) || propositions.some((p) => reserve(p, lexique))

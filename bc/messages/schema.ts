import { quantiteEn, t } from "../messages.ts"

// Ce qu'on attend d'un champ du menu écrit par un LLM (bc/schema.ts) ; le chemin du champ précède chaque message
export const schema = {
  texte: () => t("texte attendu", "text expected"),
  entier: (min: number, max: number) => t(`entier entre ${min} et ${max} attendu`, `integer between ${min} and ${max} expected`),
  positif: () => t("nombre > 0 attendu", "number > 0 expected"),
  liste: () => t("liste attendue", "list expected"),
  objet: () => t("objet attendu", "object expected"),
  uneDe: (valeurs: string[]) => t(`une de ${valeurs.join(", ")}`, `one of ${valeurs.join(", ")}`),
  semaine: () => t("format AAAA-Wss attendu", "expected format YYYY-Wnn"),
  nonCouverts: () => t("liste de { jour, moment, mangeurs } attendue", "list of { jour, moment, mangeurs } expected"),
  listeNonVide: () => t("liste non vide attendue", "non-empty list expected"),
  parJour: () => t("une entrée valide par jour attendue", "one valid entry per day expected"),
  booleen: () => t("booléen attendu", "boolean expected"),
  nombrePositifOuNul: () => t("nombre ≥ 0 attendu", "number ≥ 0 expected"),
  listeIds: () => t("liste d'ids attendue", "list of ids expected"),
  fraction: () => t("fraction entre 0 et 1 attendue", "fraction between 0 and 1 expected"),
  menuObjet: () => t("menu : objet attendu", "menu: object expected"),
}

// Le déroulé d'une session (bc/session.ts)
export const session = {
  dependance: (etape: number, dep: string) => t(`étape ${etape} : dépend de « ${dep} », absente ou placée après`, `step ${etape}: depends on "${dep}", which is missing or comes later`),
  tropActive: (etape: number, actif: number) => t(`étape ${etape} : ${actif} min actives, à découper (15 au plus)`, `step ${etape}: ${actif} active min, split it up (15 at most)`),
  sansCoupe: (etape: number, cle: string, recettes: number) =>
    t(`étape ${etape} : ${cle} pour ${recettes} recettes sans la coupe de chacune`, `step ${etape}: ${cle} for ${recettes} recipes without each one's cut`),
  fausseQuantite: (etape: number, citee: string, prevus: string) => t(`étape ${etape} : « ${citee} » ne correspond pas à ${prevus} prévus`, `step ${etape}: "${citee}" doesn't match the ${quantiteEn(prevus)} planned`),
  recetteInconnue: (etape: number, plat: string) => t(`étape ${etape} : recette inconnue « ${plat} »`, `step ${etape}: unknown recipe "${plat}"`),
  pasIngredient: (etape: number, nom: string, plat: string) => t(`étape ${etape} : ${nom} n'est pas un ingrédient de ${plat}`, `step ${etape}: ${nom} is not an ingredient of ${plat}`),
  uniteImpossible: (etape: number, unite: string, cle: string) => t(`étape ${etape} : unité « ${unite} » impossible pour ${cle}`, `step ${etape}: unit "${unite}" is not possible for ${cle}`),
  utilise: (plat: string, cle: string, fait: string, voulu: string) => t(`${plat} : ${cle} ${fait} utilisé sur ${voulu}`, `${plat}: ${cle} ${quantiteEn(fait)} used out of ${quantiteEn(voulu)}`),
}

import type { DureeMinuteur, Segment } from "./etapes.ts"
import type { CiqualFood } from "../scripts/ciqual.ts"
import type { Probleme } from "./problemes.ts"

export type Unit = "g" | "ml" | "piece"
// Les 14 allergènes à déclaration obligatoire (règlement UE 1169/2011, annexe II)
export const ALLERGENES = ["gluten", "crustaces", "oeufs", "poissons", "arachides", "soja", "lait", "fruits_a_coque", "celeri", "moutarde", "sesame", "sulfites", "lupin", "mollusques"] as const
export type Allergene = (typeof ALLERGENES)[number]
// dans l'ordre d'un parcours de magasin : la liste de courses se range ainsi
export const RAYONS = ["Fruits et légumes", "Boulangerie", "Boucherie", "Poissonnerie", "Crèmerie", "Frais", "Épicerie", "Épicerie du monde", "Épices", "Surgelés"] as const
// Origines animales pour les régimes : porc s'ajoute à viande, poisson couvre crustacés et mollusques
export const ANIMAUX = ["viande", "porc", "poisson", "lait", "oeuf", "miel"] as const
export type Animal = (typeof ANIMAUX)[number]
export type Item = {
  cat: string
  unite: Unit
  prix: number
  vendu_par?: number
  poids_piece?: number
  g_par_cs?: number
  densite?: number
  comestible?: number
  rayon: string
  // jours qu'il se garde non entamé depuis l'achat, quand le défaut de son rayon (Reference.garde_achat) est faux
  garde_achat?: number
  placard?: boolean
  allergenes?: Allergene[]
  animal?: Animal[]
  // piments et préparations qui piquent ; le poivre n'en est pas
  piquant?: true
  // conserve ou brique : ce que dit l'étiquette en rayon, « boîte de 400 g (265 g égouttés) »
  conditionnement?: string
  ciqual?: string
  ciqual_nom?: string
  ciqual_note?: string
  // code Agribalyse le plus proche quand celui du code CIQUAL manque (data/co2.json)
  co2_ciqual?: string
  // mois de saison en France (calendrier ADEME), seulement pour les fruits et légumes frais
  saison?: number[]
  alias?: string[]
  icone?: string
  statut?: "a_valider"
  candidats?: string[]
  // appris par un foyer (base, en mémoire seulement) : sans allergenes ou animal, ils sont inconnus, pas absents
  appris?: true
}
export type Catalog = Record<string, Item>
export type Line = { nom: string; qte: number; unite: string }
export type Prep = { id: string; nom: string; frigo_jours: number; congelable: boolean; ingredients: Line[]; repartition: Record<string, number> }
export type Plat = {
  id: string
  nom: string
  // celle de la recette, relue par le contrôle des allergènes ; absente d'un ancien plan
  description?: string
  cuisine: string
  portions: number
  jours: number[]
  repas?: string[]
  frigo_jours: number
  congelable: boolean
  ingredients: Line[]
  rangement?: string
  jour_j?: string
  fait?: boolean
  note?: "top" | "bien" | "bof"
  retour?: string
  // une entrée par service, comme jours : portions servies et ids des personnes servies
  parts?: number[]
  mangeurs?: string[][]
  // se mange froid sans réchauffer (salade, taboulé, wrap…)
  froid?: boolean
  // jour du plan où il est cuisiné pour le dîner, au lieu de la session ; sa conservation compte depuis ce jour
  jour_cuisson?: number
  // déjà cuisiné quand le plan a été refait : le jour du plan où il l'a été (0 : la veille du jour 1)
  cuit?: number
  // mis à la place d'un autre une fois la cuisine de ce jour passée : rien ne dit qu'il est cuisiné tant qu'il n'est ni servi ni coché
  ajoute?: true
  // enlevé puis remis au plan : il est déjà cuisiné, le jour cuit
  remis?: true
  // retiré de la semaine, il ne garde que ses repas passés : plus rien à en manger
  retire?: true
}
export type Usage = { plat: string; nom: string; qte: number; unite: string; coupe: string }
export type Step = {
  texte: string
  min: number
  pour: string[]
  fait?: boolean
  par?: string | null
  le?: string | null
  // déroulé orchestré : minutes à la main puis sans surveillance, étapes préalables, appareil occupé, ingrédients crus consommés par recette
  id?: string
  titre?: string
  actif?: number
  attente?: number
  apres?: string[]
  poste?: string
  utilise?: Usage[]
  gestes?: Segment[][]
  minuteurs?: DureeMinuteur[]
}
export type Menu = {
  semaine: string
  params: { portions: number; plats: number; budget: number; imposes?: string[]; repas?: string }
  preparations?: Prep[]
  plats: Plat[]
  session?: Step[]
  estime?: number
  depense_reelle?: number
  // personnes sans plat à un créneau ; jours entre la session et le jour 1 (0 pour un plan récent, qui commence le lendemain de la session ; négatif quand ses premiers jours sont encore au plan d'avant)
  non_couverts?: { jour: number; moment: Moment; mangeurs: string[] }[]
  decalage?: number
  // jour de la semaine du jour 1 du plan (1 lundi … 7 dimanche) ; absent d'un ancien plan, qui commence lundi
  depart?: number
  // premier repas servi d'une semaine planifiée en cours de route (session déjà passée) ; absent quand le plan part du jour 1 midi
  premier_repas?: { jour: number; moment: Moment }
  // composée une fois ses jours commencés : elle reste la semaine de tous les téléphones tant qu'il y reste à cuisiner
  en_route?: true
  signature?: string
  // recettes et portions au moment du plan : une recette modifiée depuis fait replanifier
  empreinte?: string
  // les repas que le foyer a échangés à la main
  echanges?: { jour: number; moment: Moment }[]
  // les repas restés vides auxquels on a donné un plat depuis leur jour
  combles?: { jour: number; moment: Moment; plat: string }[]
  // par plat déjà cuisiné, ce qu'il a pris dans les courses cochées quand le plan en demande moins depuis (bc/consomme.ts), dans l'unité du catalogue
  consommes?: Record<string, Line[]>
  // les plats cuisinés puis enlevés, et la date de leur cuisine : remis au plan, ils n'ont pas rajeuni
  partis?: Record<string, string>
  // leurs étapes faites, qu'ils retrouvent en revenant
  etapes_parties?: Step[]
  // le jour de la première validation ; un plan plus ancien ne le dit pas
  valide_le?: string
}
export type Regime = "omnivore" | "pescetarien" | "vegetarien" | "vegetalien"
// Quelqu'un qui mange les plats de la session, et ce qu'il ne peut ou ne veut pas manger
export type Personne = { id?: string; nom: string; regime: Regime; sans_porc: boolean; allergenes: Allergene[]; exclus: string[]; a_eviter: string[] }
export type Moment = "midi" | "soir"
// repas : 14 cases du lundi midi au dimanche soir, null = pas concerné ; part : 1 adulte, 0,5 enfant
export type Mangeur = Personne & { id: string; part: number; repas: ("maison" | "emporter" | null)[]; micro_ondes: boolean }
// exclus et a_eviter : contraintes de tout le foyer (CLI) ; personnes : celles qui mangent, chacune mange chaque plat
export type Foyer = {
  budget_max: number
  session_max_min: number
  anti_repetition_semaines: number
  exclus: string[]
  a_eviter: string[]
  cuisines: string[]
  cuisiniers?: number
  lieu_courses?: string | null
  personnes?: Personne[]
} & Record<string, unknown>
export type Reference = {
  groupes: Record<string, { min: number; max: number; ref: Record<string, number> }>
  autres: string[]
  // kg CO2e par portion : jusqu'à faible ≈ repas végétarien (0,85), au-delà d'eleve ≈ entre porc (1,65) et bœuf (4,97), repas types ADEME Impact CO2
  co2: { faible: number; eleve: number }
  libres?: string[]
  // jamais achetés ni à vérifier (l'eau du robinet)
  gratuits?: string[]
  // jours qu'un article du rayon se garde non entamé depuis l'achat, valeurs prudentes
  garde_achat: Record<string, number>
  nutrition: { kcal_min: number; kcal_max: number; proteines_min: number; lipides_max: number; ags_max: number; sel_max: number; fibres_min: number }
}
export type Data = {
  // le créneau du prochain repas du plan (0 : jour 1 midi) : un régime ne juge plus un repas passé ; absent, tout est à venir
  debut?: number
  catalog: Catalog
  reference: Reference
  foyer: Foyer
  history: Menu[]
  ciqual: Record<string, CiqualFood>
}
export type Report = {
  // verifier : codes des allergies du foyer (ALLERGENES), et des origines que ses régimes interdisent (ANIMAUX), à lire sur l'étiquette
  // recettes : d'où vient l'article, avec la quantité propre à chaque recette (même article partagé listé sous chacune)
  courses: { rayon: string; nom: string; besoin: string; achat: string; surplus: boolean; cout: number; verifier: string[]; recettes: { recette: string; quantite: string }[] }[]
  // cout et achat : l'article entier, s'il fallait l'acheter ; rayon et recettes : pour l'afficher comme une ligne de courses normale quand il est marqué « à acheter »
  placard: { rayon: string; nom: string; quantite: string; achat: string; cout: number; verifier: string[]; recettes: { recette: string; quantite: string }[] }[]
  // ce qu'il restera des achats, et comment le garder
  restes: { nom: string; quantite: string; conseil: string }[]
  repartition: { nom: string; total: string; parts: { id: string; recette: string; quantite: string; plats: { plat: string; quantite: string }[] }[]; reste: string | null }[]
  planning: { jour: number; repas: { moment: string | null; id: string; plat: string; parts: number; mangeurs: string[]; congele: boolean }[] }[]
  congelateur: string[]
  nutrition: { plat: string; portion: Nutrition }[]
  nutrition_jour: { jour: number; total: Nutrition }[]
  couts: { plat: string; total: number; portion: number }[]
  session_min: number
  // par étape de la session, les ingrédients (clés du catalogue) qu'elle utilise
  ingredients_etapes: string[][]
}
export type Result = { errors: Probleme[]; warnings: Probleme[]; out: string; paid: number } & Report
export const NUTRIENTS = ["kcal", "proteines", "glucides", "lipides", "sucres", "fibres", "ags", "sel"] as const
export type Nutrition = Record<(typeof NUTRIENTS)[number], number>

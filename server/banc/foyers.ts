// Les 12 foyers fictifs du banc. `interdits` est la vérité du banc : les articles de recettes.ts que la personne ne doit jamais avoir,
// écrits à la main pour ne pas relire la règle de l'application.
import type { Profil, Reglages } from "../schemas.ts"

export type Membre = { nom: string; profil: Partial<Profil>; exclus?: string[]; interdits?: string[] }
export type FoyerDuBanc = { nom: string; membres: Membre[]; reglages: Partial<Reglages>; soir?: number }

// 14 cases du lundi midi au dimanche soir : m à la maison, e à emporter, - absent
const repas = (grille: string) => [...grille].map((c) => (c === "m" ? "maison" : c === "e" ? "emporter" : null)) as Profil["repas"]
const SOIRS = repas("-m".repeat(7))
const SEMAINE = repas("mmmmmmmmmm----")
const TOUT = repas("m".repeat(14))
const BUREAU = repas("emememememmm--")

const qui = (nom: string, over: Partial<Profil> = {}, reste: Partial<Membre> = {}): Membre => ({
  nom,
  profil: { part: 1, regime: "omnivore", sans_porc: false, allergenes: [], repas: SEMAINE, micro_ondes: true, ...over },
  ...reste,
})

const ARACHIDES = ["cacahuète", "beurre de cacahuète"]
const GLUTEN = ["semoule de couscous", "boulgour", "pâtes courtes", "pâtes longues", "orzo", "feuilles de lasagne", "pain pita", "tortilla de blé", "sauce soja", "gochujang"]
const LAIT = ["comté", "mozzarella", "feta AOP", "halloumi", "parmesan", "chèvre frais", "ricotta", "emmental râpé", "crème liquide", "crème fraîche légère", "yaourt à la grecque", "yaourt nature", "pesto"]
const COQUE = ["noix", "pesto"]
const OEUFS = ["œuf", "mayonnaise", "pesto", "feuilles de lasagne"]
const SESAME = ["tahini", "huile de sésame", "graines de sésame"]
const CRUSTACES = ["crevette crue"]
const PORC = ["sauté de porc", "saucisse de Toulouse"]
const VIANDE = [...PORC, "cuisse de poulet", "filet de dinde", "bœuf haché 5 %", "bœuf haché 15 %", "blanc de poulet", "bœuf à bourguignon", "sauté d'agneau", "pilon de poulet"]
const POISSON = ["pavé de saumon", "filet de cabillaud", "thon au naturel", "crevette crue", "filet de merlu", "filet de lieu noir", "moule", "filet de maquereau", "sauce nuoc-mâm"]
const ANIMAL = [...VIANDE, ...POISSON, ...LAIT, "œuf", "mayonnaise", "feuilles de lasagne", "miel"]

export const FOYERS: FoyerDuBanc[] = [
  { nom: "couple omnivore", membres: [qui("Alex"), qui("Sam")], reglages: {} },
  {
    nom: "famille, enfant arachides",
    membres: [qui("Noa"), qui("Lou"), qui("Mia", { part: 0.5, allergenes: ["arachides"] }, { interdits: ARACHIDES }), qui("Tom", { part: 0.5 })],
    reglages: { budget_max: 120 },
  },
  {
    nom: "gluten, lait, fruits à coque",
    membres: [qui("Inès", { allergenes: ["gluten", "lait"] }, { interdits: [...GLUTEN, ...LAIT] }), qui("Paul", { allergenes: ["fruits_a_coque"] }, { interdits: COQUE })],
    reglages: {},
  },
  { nom: "vegan et omnivore", membres: [qui("Léa", { regime: "vegetalien" }, { interdits: ANIMAL }), qui("Max")], reglages: {} },
  {
    nom: "végétarienne, sans coriandre",
    membres: [qui("Zoé", { regime: "vegetarien" }, { interdits: [...VIANDE, ...POISSON] }), qui("Hugo", {}, { exclus: ["coriandre"], interdits: ["coriandre fraîche"] }), qui("Lila", { part: 0.5 })],
    reglages: {},
  },
  {
    nom: "pescétarien et sans porc",
    membres: [qui("Adam", { regime: "pescetarien" }, { interdits: VIANDE }), qui("Nour", { sans_porc: true }, { interdits: PORC })],
    reglages: {},
  },
  { nom: "boîtes sans micro-ondes", membres: [qui("Jules", { repas: BUREAU, micro_ondes: false })], reglages: { budget_max: 60 } },
  { nom: "budget serré", membres: [qui("Eva", { repas: TOUT }), qui("Liam", { repas: TOUT }), qui("Ava", { part: 0.5, repas: SOIRS })], reglages: { budget_max: 80 } },
  { nom: "sans four", membres: [qui("Rose"), qui("Gabin")], reglages: { equipement: ["airfryer"] } },
  {
    nom: "semaines de fêtes",
    membres: [qui("Mamie", { repas: TOUT }), qui("Papi", { repas: TOUT }), qui("Iris", { repas: TOUT }), qui("Marc", { repas: TOUT }), qui("Nina", { part: 0.5, repas: TOUT })],
    reglages: { budget_max: 250, jours_off: [4, 5], session_max_min: 300 },
  },
  {
    nom: "crustacés, œufs, sésame",
    membres: [qui("Yanis", { allergenes: ["crustaces", "oeufs", "sesame"] }, { interdits: [...CRUSTACES, ...OEUFS, ...SESAME] }), qui("Chloé", {}, { exclus: ["champignon"], interdits: ["champignon de Paris"] })],
    reglages: {},
  },
  { nom: "session le mercredi, un soir cuisiné", membres: [qui("Théo", { repas: TOUT }), qui("Jade", { repas: SOIRS })], reglages: { jour_session: 3, budget_max: 90 }, soir: 4 },
]

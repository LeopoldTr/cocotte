import type { Equipement, LIEUX_COURSES } from "../referentiel.ts"
import type { Pays } from "../saisons.ts"
import type { RAYONS, Regime } from "../types.ts"

// Le référentiel lu par une app en anglais ; les ingrédients restent en français, comme les recettes
export const EQUIPEMENTS_EN: Record<Equipement, { libelle: string; exemples: string | null }> = {
  four: { libelle: "Oven", exemples: null },
  micro_ondes: { libelle: "Microwave", exemples: null },
  airfryer: { libelle: "Air fryer", exemples: null },
  robot_cuiseur: { libelle: "Cooking robot", exemples: "Thermomix, Monsieur Cuisine…" },
  autocuiseur: { libelle: "Pressure cooker", exemples: "Cookeo, Instant Pot" },
  mijoteuse: { libelle: "Slow cooker", exemples: null },
  mixeur: { libelle: "Hand blender", exemples: null },
  blender: { libelle: "Blender", exemples: null },
  robot_patissier: { libelle: "Stand mixer", exemples: null },
  plancha: { libelle: "Plancha", exemples: null },
  cuiseur_vapeur: { libelle: "Steamer", exemples: null },
}

export const REGIMES_EN: Record<Regime, { court: string; resume: string; aide: string }> = {
  omnivore: { court: "Everything", resume: "eats everything", aide: "Eats everything" },
  pescetarien: { court: "Fish", resume: "pescatarian", aide: "Pescatarian: fish, no meat" },
  vegetarien: { court: "Veggie", resume: "vegetarian", aide: "Vegetarian: no meat, no fish" },
  vegetalien: { court: "Vegan", resume: "vegan", aide: "Vegan: nothing from animals" },
}

export const LIEUX_COURSES_EN: Record<keyof typeof LIEUX_COURSES, { libelle: string; resume: string }> = {
  marche: { libelle: "Market", resume: "at the market" },
  supermarche: { libelle: "Supermarket", resume: "at the supermarket" },
  drive: { libelle: "Click and collect", resume: "by click and collect" },
  mixte: { libelle: "A bit of everything", resume: "market and supermarket" },
}

export const RAYONS_EN: Record<(typeof RAYONS)[number], string> = {
  "Fruits et légumes": "Fruit and vegetables",
  Boulangerie: "Bakery",
  Boucherie: "Butcher",
  Poissonnerie: "Fishmonger",
  Crèmerie: "Dairy",
  Frais: "Chilled",
  Épicerie: "Dry goods",
  "Épicerie du monde": "World foods",
  Épices: "Spices",
  Surgelés: "Frozen",
}

// Les envies proposées d'un toucher ; le vocabulaire français (data/envies.json) sert aussi de version aux envies enregistrées, il ne change pas
export const ENVIES_EN: Record<string, string> = {
  reconfortant: "Comforting",
  frais_leger: "Fresh and light",
  gourmand: "Indulgent",
  depaysant: "From afar",
  classique: "Family classic",
  parfume: "Spicy and fragrant",
  festif: "For guests",
  estival: "Summery",
}

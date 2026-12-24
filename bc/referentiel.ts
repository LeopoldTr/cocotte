import type { Langue } from "./messages.ts"
import { EQUIPEMENTS_EN, LIEUX_COURSES_EN, RAYONS_EN, REGIMES_EN } from "./messages/referentiel.ts"
import { ALLERGENE_EN } from "./messages/regimes.ts"
import { ALLERGENE_NOM } from "./regimes.ts"
import { PAYS } from "./saisons.ts"
import { ALLERGENES, RAYONS, type Regime } from "./types.ts"

// Les vocabulaires partagés avec l'app, servis par GET /reference : l'app n'en garde aucune copie

// l'équipement du foyer en plus des plaques de cuisson
export const EQUIPEMENTS = {
  four: { libelle: "Four", exemples: null },
  micro_ondes: { libelle: "Micro-ondes", exemples: null },
  airfryer: { libelle: "Airfryer", exemples: null },
  robot_cuiseur: { libelle: "Robot cuiseur", exemples: "Thermomix, Monsieur Cuisine…" },
  autocuiseur: { libelle: "Autocuiseur", exemples: "Cookeo, cocotte-minute" },
  mijoteuse: { libelle: "Mijoteuse", exemples: null },
  mixeur: { libelle: "Mixeur plongeant", exemples: null },
  blender: { libelle: "Blender", exemples: null },
  robot_patissier: { libelle: "Robot pâtissier", exemples: null },
  plancha: { libelle: "Plancha", exemples: null },
  cuiseur_vapeur: { libelle: "Cuiseur vapeur", exemples: null },
} as const satisfies Record<string, { libelle: string; exemples: string | null }>
export type Equipement = keyof typeof EQUIPEMENTS
// tel que le lit un modèle : « robot cuiseur (Thermomix, Monsieur Cuisine…) »
export const appareil = (e: Equipement) => EQUIPEMENTS[e].libelle.toLowerCase() + (EQUIPEMENTS[e].exemples ? ` (${EQUIPEMENTS[e].exemples})` : "")

// libellé du bouton, du résumé d'un profil, de la bulle d'aide
export const REGIMES_LIBELLES: Record<Regime, { court: string; resume: string; aide: string }> = {
  omnivore: { court: "Tout", resume: "mange de tout", aide: "Mange de tout" },
  pescetarien: { court: "Poisson", resume: "pescétarien", aide: "Pescétarien : du poisson, pas de viande" },
  vegetarien: { court: "Végé", resume: "végétarien", aide: "Végétarien : ni viande ni poisson" },
  vegetalien: { court: "Vegan", resume: "vegan", aide: "Vegan : rien d'origine animale" },
}

// où le foyer fait ses courses : libellé, fin de phrase du résumé
export const LIEUX_COURSES = {
  marche: { libelle: "Marché", resume: "au marché" },
  supermarche: { libelle: "Supermarché", resume: "au supermarché" },
  drive: { libelle: "Drive", resume: "au drive" },
  mixte: { libelle: "Un peu de tout", resume: "marché et supermarché" },
} as const

export const cles = <T extends object>(o: T) => Object.keys(o) as [keyof T & string, ...(keyof T & string)[]]

const paysEn = new Intl.DisplayNames("en", { type: "region" })

export const referentiel = (langue: Langue = "fr") => {
  const en = langue === "en"
  return {
    equipements: cles(EQUIPEMENTS).map((cle) => ({ cle, ...(en ? EQUIPEMENTS_EN : EQUIPEMENTS)[cle] })),
    regimes: cles(REGIMES_LIBELLES).map((cle) => ({ cle, ...(en ? REGIMES_EN : REGIMES_LIBELLES)[cle] })),
    allergenes: ALLERGENES.map((cle) => ({ cle, libelle: (en ? ALLERGENE_EN : ALLERGENE_NOM)[cle] })),
    pays: cles(PAYS).map((cle) => ({ cle, nom: en ? (paysEn.of(cle) ?? cle) : PAYS[cle].nom })),
    lieux_courses: cles(LIEUX_COURSES).map((cle) => ({ cle, ...(en ? LIEUX_COURSES_EN : LIEUX_COURSES)[cle] })),
    // les noms gardés en base, dans l'ordre d'un magasin ; ce qui s'affiche est à côté
    rayons: [...RAYONS],
    rayons_noms: RAYONS.map((cle) => ({ cle, libelle: en ? RAYONS_EN[cle] : cle })),
  }
}

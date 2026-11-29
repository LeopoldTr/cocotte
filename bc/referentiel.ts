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

export const referentiel = () => ({
  equipements: Object.entries(EQUIPEMENTS).map(([cle, e]) => ({ cle, ...e })),
  regimes: Object.entries(REGIMES_LIBELLES).map(([cle, r]) => ({ cle, ...r })),
  allergenes: ALLERGENES.map((cle) => ({ cle, libelle: ALLERGENE_NOM[cle] })),
  pays: Object.entries(PAYS).map(([cle, p]) => ({ cle, nom: p.nom })),
  lieux_courses: Object.entries(LIEUX_COURSES).map(([cle, l]) => ({ cle, ...l })),
  rayons: [...RAYONS],
})

import { z } from "zod"
import { ALLERGENES } from "../bc/types.ts"
import { cles, EQUIPEMENTS, LIEUX_COURSES, REGIMES_LIBELLES } from "../bc/referentiel.ts"
import { PAYS } from "../bc/saisons.ts"

// les messages de validation remontent tels quels jusqu'à l'écran
z.config(z.locales.fr())

// Plafonds partout : l'API est publique et partage le disque du serveur.
const noNul = (s: string) => !s.includes("\0")
export const text = z.string().trim().min(1).max(200).refine(noNul, "caractère nul interdit")
export const long = z.string().max(2000).refine(noNul, "caractère nul interdit")
export const WEEK = /^\d{4}-W(0[1-9]|[1-4]\d|5[0-3])$/
export const Preferences = z.object({ exclus: z.array(text).max(50), a_eviter: z.array(text).max(50), aime: z.array(text).max(50), notes: long })
export type Preferences = z.infer<typeof Preferences>
// repas : 14 cases, (jour - 1) * 2 + (soir ? 1 : 0), du lundi midi au dimanche soir ; null = pas concerné (cantine, restaurant, cuisiné à part)
const Profil = z.object({
  part: z.literal([1, 0.5]),
  regime: z.enum(cles(REGIMES_LIBELLES)),
  sans_porc: z.boolean(),
  allergenes: z.array(z.enum(ALLERGENES)).max(ALLERGENES.length),
  repas: z.array(z.enum(["maison", "emporter"]).nullable()).length(14),
  micro_ondes: z.boolean(),
})
export type Profil = z.infer<typeof Profil>
// à un séjour, on prend tous ses repas sur place
export const PROFIL_SEJOUR: Profil = { part: 1, regime: "omnivore", sans_porc: false, allergenes: [], repas: Array.from({ length: 14 }, () => "maison" as const), micro_ondes: true }
// profil et préférences partiels, fusionnés dans ceux de la personne
export const Personne = z.object({ nom: text.optional(), profil: Profil.partial().optional(), preferences: Preferences.partial().optional() })
const JOUR = z.literal([1, 2, 3, 4, 5, 6, 7])
export const Reglages = z.object({
  budget_max: z.number().positive(),
  session_max_min: z.number().int().positive(),
  anti_repetition_semaines: z.number().int().min(0),
  cuisines: z.array(text).min(1).max(50),
  equipement: z.array(z.enum(cles(EQUIPEMENTS))).max(cles(EQUIPEMENTS).length).refine((l) => new Set(l).size === l.length, "en double"),
  contenants: long,
  lieu: long,
  style: long,
  cuisiniers: z.literal([1, 2]),
  // n'importe quel jour, 1 lundi … 7 dimanche : le plan commence le lendemain
  jour_session: JOUR,
  // les jours de la semaine où le foyer ne mange pas le plan (repas de famille, restaurant…) : personne n'y est servi
  jours_off: z.array(JOUR).max(6).refine((l) => new Set(l).size === l.length, "en double"),
  // null : pas encore dit
  jour_courses: JOUR.nullable(),
  lieu_courses: z.enum(cles(LIEUX_COURSES)).nullable(),
  // pour les produits de saison ; null : pas encore dit, la France par défaut
  pays: z.enum(cles(PAYS)).nullable(),
  // place en portions, null si inconnue
  congelateur: z.number().int().min(0).nullable(),
  // questionnaire d'accueil terminé
  pret: z.boolean(),
})
export type Reglages = z.infer<typeof Reglages>

export const DEFAULT_REGLAGES: Reglages = {
  budget_max: 100,
  session_max_min: 240,
  anti_repetition_semaines: 4,
  cuisines: ["levantine", "turque", "grecque", "marocaine", "persane", "géorgienne", "indienne", "thaïlandaise", "vietnamienne", "coréenne", "japonaise", "mexicaine", "américaine", "italienne", "espagnole", "française"],
  equipement: [],
  contenants: "",
  lieu: "",
  style: "",
  cuisiniers: 1,
  jour_session: 7,
  jours_off: [],
  jour_courses: null,
  lieu_courses: null,
  pays: null,
  congelateur: null,
  pret: false,
}

const Line = z.object({ nom: text, qte: z.number().positive(), unite: z.enum(["g", "ml", "piece", "cs", "cc"]) })
export const Recette = z.object({
  // nom et description : deux textes autonomes, jamais recomposés ni découpés l'un de l'autre (ils seront traduits chacun)
  nom: text,
  description: long.default(""),
  cuisine: text,
  portions: z.number().int().positive(),
  ingredients: z.array(Line).min(1).max(100),
  etapes: z.array(z.object({ texte: long.pipe(z.string().min(1)), min: z.number().min(0).max(600) })).max(50),
  frigo_jours: z.number().int().min(0).max(4),
  congelable: z.boolean(),
  // se mange froid sans réchauffer (salade, taboulé, wrap…)
  froid: z.boolean().default(false),
  jour_j: long.default(""),
  rangement: long.default(""),
})
export type Recette = z.infer<typeof Recette>
export type RecetteChoisie = Recette & { id: string; choisies: number }

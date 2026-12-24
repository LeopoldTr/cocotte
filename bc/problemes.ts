import type { Langue, Texte } from "./messages.ts"

// La gravité de chaque catégorie du contrôle, décidée ici seulement : une erreur bloquante empêche de valider la semaine ou de publier une recette du catalogue
const BLOQUANTES = {
  catalogue: true,
  allergene: true,
  exclu: true,
  conservation: true,
  repas: true,
  regime: true,
  doublon: true,
  portions: false,
  structure: false,
  historique: false,
  session: false,
  budget: false,
  schéma: false,
  étape: false,
  équilibre: false,
  nutrition: false,
  reste: false,
  variété: false,
  "à éviter": false,
  étiquette: false,
  soir: false,
} as const

export type Code = keyof typeof BLOQUANTES
// texte : le français (comparaisons, CLI, banc) ; textes : toutes les langues, rendues à l'affichage
export type Probleme = { code: Code; bloquante: boolean; texte: string; textes: Texte }

export const erreur = (code: Code, textes: Texte): Probleme => ({ code, bloquante: BLOQUANTES[code], texte: textes.fr, textes })
// une alerte se lit, elle ne bloque jamais
export const alerte = (code: Code, textes: Texte): Probleme => ({ code, bloquante: false, texte: textes.fr, textes })

// « [code] texte » : la forme lue par le LLM (réglée au banc) et affichée par la CLI
export const enClair = (p: Probleme) => `[${p.code}] ${p.texte}`

// ce que l'utilisateur lit : une virgule à la place du tiret long, gardé pour le LLM et la CLI
export const lisible = (p: Probleme): Texte => ({ fr: p.textes.fr.replaceAll(" — ", ", "), en: p.textes.en.replaceAll(" — ", ", ") })

// la forme que l'API renvoie : le texte dans la langue demandée
export const vue = (p: Probleme, langue: Langue) => ({ code: p.code, bloquante: p.bloquante, texte: lisible(p)[langue] })
export const enClairDans = (p: Probleme, langue: Langue) => `[${p.code}] ${p.textes[langue]}`

export const uniques = (ps: Probleme[]) => [...new Map(ps.map((p) => [enClair(p), p])).values()]

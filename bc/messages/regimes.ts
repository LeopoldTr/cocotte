import { norm } from "../commun.ts"
import { t } from "../messages.ts"
import type { Texte } from "../messages.ts"
import type { Allergene, Regime } from "../types.ts"

const ALLERGENE_EN: Record<Allergene, string> = {
  gluten: "gluten",
  crustaces: "crustaceans",
  oeufs: "eggs",
  poissons: "fish",
  arachides: "peanuts",
  soja: "soy",
  lait: "milk",
  fruits_a_coque: "tree nuts",
  celeri: "celery",
  moutarde: "mustard",
  sesame: "sesame",
  sulfites: "sulphites",
  lupin: "lupin",
  mollusques: "molluscs",
}

const REGIME_EN: Record<Regime, string> = { omnivore: "omnivore", pescetarien: "pescatarian", vegetarien: "vegetarian", vegetalien: "vegan" }

const de = (nom: string) => (/^[aeiouh]/.test(norm(nom)) ? `d'${nom}` : `de ${nom}`)
// « (régime végétarien) » → « régime végétarien », le motif d'une exclusion sans ses parenthèses
export const sansParentheses = (motif: Texte): Texte => t(motif.fr.replace(/^\((.*)\)$/, "$1"), motif.en.replace(/^\((.*)\)$/, "$1"))

// Pourquoi une personne ne peut pas manger un article (bc/regimes.ts) ; les écarts le lisent après « Prénom », les alertes entre parenthèses
export const motifs = {
  allergene: (a: Allergene, fr: string) => t(fr, ALLERGENE_EN[a]),
  regime: (r: Regime, nom: string) => t(`(régime ${nom})`, `(${REGIME_EN[r]} diet)`),
  sansPorc: () => t("(sans porc)", "(no pork)"),
  neMangePas: (terme: string) => t(`ne mange pas ${terme}`, `doesn't eat ${terme}`),
  prefereEviter: (terme: string) => t(`préfère éviter ${terme}`, `prefers to avoid ${terme}`),
  allergenesInconnus: () => t("allergènes inconnus", "unknown allergens"),
  origineInconnue: () => t("origine inconnue", "unknown origin"),
}

// Les phrases d'une recette qui pose problème à un mangeur (alertes de l'idée)
export const phrasesAlertes = {
  allergie: (qui: string, motif: Texte, articles: string) => t(`allergie ${de(qui)} : ${motif.fr} (${articles})`, `${qui}'s allergy: ${motif.en} (${articles})`),
  neLaMangeraPas: (qui: string, motifs: Texte[]) =>
    t(
      `${qui} ne la mangera pas (${motifs.map((x) => x.fr).join(", ")}) : un autre plat lui sera servi`,
      `${qui} won't eat it (${motifs.map((x) => x.en).join(", ")}): another dish will be served`,
    ),
  etiquette: (motif: Texte, articles: string) => t(`${motif.fr} : ${articles} — vérifier l'étiquette`, `${motif.en}: ${articles} — check the label`),
  aEviter: (qui: string, motif: Texte, articles: string) => t(`${qui} ${motif.fr} : ${articles}`, `${qui} ${motif.en}: ${articles}`),
}

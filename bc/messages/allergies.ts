import { t } from "../messages.ts"
import type { Texte } from "../messages.ts"
import type { Allergene } from "../types.ts"

// « allergique aux arachides », « aucune arachide » : le genre et le nombre de chaque allergène
const FR: Record<Allergene, [a: string, aucun: string]> = {
  gluten: ["au gluten", "Aucun gluten"],
  crustaces: ["aux crustacés", "Aucun crustacé"],
  oeufs: ["aux œufs", "Aucun œuf"],
  poissons: ["au poisson", "Aucun poisson"],
  arachides: ["aux arachides", "Aucune arachide"],
  soja: ["au soja", "Aucun soja"],
  lait: ["au lait", "Aucun lait"],
  fruits_a_coque: ["aux fruits à coque", "Aucun fruit à coque"],
  celeri: ["au céleri", "Aucun céleri"],
  moutarde: ["à la moutarde", "Aucune moutarde"],
  sesame: ["au sésame", "Aucun sésame"],
  sulfites: ["aux sulfites", "Aucun sulfite"],
  lupin: ["au lupin", "Aucun lupin"],
  mollusques: ["aux mollusques", "Aucun mollusque"],
}

const liste = (xs: Texte[], langue: "fr" | "en") => [...new Set(xs.map((x) => x[langue]))].join(", ")

// Les allergies du foyer face aux plats choisis, en phrases à afficher telles quelles
export const msgAllergies = {
  titre: (qui: string, a: Allergene, en: string) => t(`${qui} est allergique ${FR[a][0]}`, `${qui} is allergic to ${en}`),
  // jamais « sans arachides » : le contrôle a lu les ingrédients, il ne promet rien de plus
  aucun: (a: Allergene, en: string) => t(`${FR[a][1]} dans les ingrédients.`, `No ${en} in the ingredients.`),
  contient: (recette: string, articles: string[]) => t(`« ${recette} » contient : ${articles.join(", ")}.`, `“${recette}” contains: ${articles.join(", ")}.`),
  nomme: (recette: string, mentions: Texte[]) => t(`« ${recette} » nomme ${liste(mentions, "fr")}.`, `“${recette}” names ${liste(mentions, "en")}.`),
  nie: (annule: Texte[]) => t(` La recette dit « sans », mais ce n'est pas cru à cause de ${liste(annule, "fr")}.`, ` The recipe says “without”, but that is not trusted because of ${liste(annule, "en")}.`),
}

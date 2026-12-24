import { point, t } from "../messages.ts"
import type { Texte } from "../messages.ts"
import { num } from "../commun.ts"

export const msgRecherche = {
  aucuneRecette: () => t("aucune recette ne convient au foyer (allergies, régimes, équipement, plats mangés récemment)", "no recipe suits the household (allergies, diets, equipment, recently eaten dishes)"),
  budget: (budget: number, cout: number) =>
    t(`le budget de ${num(budget)} € est trop bas, la semaine la moins chère trouvée coûte ${num(cout)} €`, `the €${point(num(budget))} budget is too low, the cheapest week found costs €${point(num(cout))}`),
  repas: (repas: Texte) =>
    t(
      `des repas restent sans plat (${repas.fr}), les recettes disponibles ne se gardent pas jusque-là ou ne se répartissent pas entre vous`,
      `some meals have no dish (${repas.en}): the available recipes don't keep that long or can't be split between you`,
    ),
}

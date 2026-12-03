import { t } from "../messages.ts"

const accord = (n: number, fr: string, en: string) => t(`${n} ${fr}${n > 1 ? "s" : ""}`, `${n} ${en}${n === 1 ? "" : "s"}`)

// Ce que le serveur MCP répond à l'assistant (server/mcp.ts) ; les consignes et les descriptions d'outils restent en français, que l'assistant lit très bien
export const mcp = {
  aucunArticle: (terme: string) => t(`aucun article ne contient « ${terme} » : prends l'ingrédient le plus proche du catalogue`, `no item contains "${terme}": pick the closest ingredient in the catalogue`),
  aCorriger: () => t("À corriger :", "To fix:"),
  passentLeControle: (n: number) => t(`Les ${n} recettes passent le contrôle.`, `All ${n} recipes pass the check.`),
  brouillon: (noms: string[]) =>
    t(
      `Brouillon de la semaine : ${noms.join(", ")}. Pour corriger, renvoie seulement les recettes modifiées, sous le même nom, et retire celles que tu abandonnes avec retirer ; ajoute-les ensuite avec ajouter_recettes sans les renvoyer.`,
      `Week draft: ${noms.join(", ")}. To fix them, send back only the changed recipes, under the same name, and remove the ones you drop with retirer; then add them with ajouter_recettes without sending them again.`,
    ),
  brouillonVide: () => t("Le brouillon de la semaine est vide : passe des recettes.", "The week draft is empty: send recipes."),
  brouillonPlein: (noms: string[]) => t(`Le brouillon dépasserait 7 recettes (${noms.join(", ")}) : retire-en avec retirer.`, `The draft would exceed 7 recipes (${noms.join(", ")}): remove some with retirer.`),
  absentsDuBrouillon: (noms: string[]) => t(`Pas dans le brouillon : ${noms.join(", ")}.`, `Not in the draft: ${noms.join(", ")}.`),
  aucuneAjoutee: () => t("Aucune recette ajoutée :", "No recipe added:"),
  dejaDansLaSemaine: (semaine: string) => t(`Ces recettes sont déjà dans la semaine ${semaine}.`, `These recipes are already in week ${semaine}.`),
  dejaLa: (nom: string) => t(`${nom} : déjà dans la semaine`, `${nom}: already in the week`),
  ajoutees: (semaine: string, noms: string[]) => t(`Ajoutées à la semaine ${semaine} : ${noms.join(", ")}.`, `Added to week ${semaine}: ${noms.join(", ")}.`),
  ecartees: (n: number) => t(`${accord(n, "écartée", "set aside").fr}.`, `${n} set aside.`),
  choisies: (n: number) => t(`${accord(n, "recette", "recipe").fr} déjà choisie${n > 1 ? "s" : ""} dans la semaine.`, `${accord(n, "recipe", "recipe").en} already chosen in the week.`),
  signale: () => t("Signalé par le contrôle :", "Flagged by the check:"),
  retrouver: () => t("Le foyer les retrouve dans l'onglet Semaine de l'application.", "The household will find them in the app's Week tab."),
}

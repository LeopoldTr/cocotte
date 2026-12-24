import { t } from "../messages.ts"
import type { Texte } from "../messages.ts"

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
  rappelAllergies: () =>
    t(
      "Allergie dans le foyer : le contrôle aide, mais ne voit pas tout. Dis à l'utilisateur de toujours lire la recette et l'étiquette des produits.",
      "Allergy in the household: the check helps but can miss things. Tell the user to always read the recipe and the product labels.",
    ),
  semaineVue: (semaine: string, valide: boolean, objectif: number, choisies: number) =>
    t(
      `Semaine ${semaine} : menu ${valide ? "validé" : "pas encore validé"} ; ${choisies} portions choisies sur un objectif de ${objectif}.`,
      `Week ${semaine}: menu ${valide ? "validated" : "not validated yet"}; ${choisies} portions chosen out of a target of ${objectif}.`,
    ),
  idees: () => t("Idées de la semaine :", "The week's ideas:"),
  aucuneIdee: () => t("Aucune idée dans la semaine : ajoute-en avec ajouter_recettes.", "No idea in the week: add some with ajouter_recettes."),
  portions: (n: number) => t(n ? `${n} portions` : "pas choisie", n ? `${n} portions` : "not chosen"),
  cuisineeLeSoir: (jour: Texte) => t(`, cuisinée ${jour.fr} soir`, `, cooked ${jour.en} evening`),
  apercu: (cout: number, budget: number, servis: number, total: number) =>
    t(`Aperçu : ${cout} € pour un budget de ${budget} € ; ${servis} repas couverts sur ${total}.`, `Preview: ${cout} € for a budget of ${budget} €; ${servis} meals covered out of ${total}.`),
  aucunApercu: () => t("Aperçu : aucune recette choisie.", "Preview: no recipe chosen."),
  bloquantes: () => t("À corriger avant de valider :", "To fix before validating:"),
  soirs: () => t("Soirs de cuisson à revoir (sans bloquer) :", "Cooking evenings to review (not blocking):"),
  nomInconnu: (noms: string[], idees: string[]) =>
    t(
      `Pas dans les idées de la semaine : ${noms.join(", ")}. Idées disponibles : ${idees.join(", ") || "aucune"}.`,
      `Not among the week's ideas: ${noms.join(", ")}. Available ideas: ${idees.join(", ") || "none"}.`,
    ),
  nomAmbigu: (noms: string[]) =>
    t(`Plusieurs idées portent ce nom : ${noms.join(", ")}. Désigne-les par leur identifiant entre crochets.`, `Several ideas share this name: ${noms.join(", ")}. Refer to them by the identifier in brackets.`),
  choisiesMaj: (n: number) => t(`${n} recette${n > 1 ? "s" : ""} mise${n > 1 ? "s" : ""} à jour.`, `${n} recipe${n === 1 ? "" : "s"} updated.`),
  ecarteesMaj: (noms: string[]) => t(`Écartées de la semaine : ${noms.join(", ")}.`, `Set aside from the week: ${noms.join(", ")}.`),
  plusTard: (date: string) => t(`Courses prévues le ${date} ; à acheter plus tard, elles ne tiendraient pas jusqu'au jour où elles sont cuisinées :`, `Shopping planned on ${date}; to buy later, they would not keep until the day they are cooked:`),
  des: (nom: string, date: string) => t(`${nom} (dès le ${date})`, `${nom} (from ${date})`),
  enPlusieursFois: (nom: string, dates: string[]) =>
    t(`${nom} (à acheter en ${dates.length} fois : ${dates.map((d) => `dès le ${d}`).join(", puis ")})`, `${nom} (to buy in ${dates.length} goes: ${dates.map((d) => `from ${d}`).join(", then ")})`),
  avantCourses: (date: string) => t(`Déjà cuisinés avant les courses du ${date} : à acheter pour leurs cuissons suivantes, ou avancer les courses :`, `Already cooked before the shopping on ${date}: buy them for their later cookings, or shop earlier:`),
  cuisineAvant: (nom: string, date: string) => t(`${nom} (cuisiné le ${date} : avant ces courses)`, `${nom} (cooked on ${date}: before this shopping)`),
  toutDAvance: (date: string) => t(`Courses prévues le ${date} : tout se garde jusqu'au jour où il est cuisiné.`, `Shopping planned on ${date}: everything keeps until the day it is cooked.`),
  peremptionCourte: () => t("Date de péremption lue avant le jour où l'article est cuisiné :", "Use-by date read before the day the item is cooked:"),
  planInchange: () => t("Plan inchangé : la sélection est la même, le déroulé et les étapes cochées sont conservés.", "Plan unchanged: same selection, so the schedule and ticked steps are kept."),
  planFait: (remplace: boolean) =>
    remplace
      ? t("Plan recalculé : le menu précédent est remplacé et le déroulé de cuisine repart de zéro (les étapes déjà cochées sont perdues).", "Plan recomputed: the previous menu is replaced and the cooking schedule restarts from scratch (ticked steps are lost).")
      : t("Plan validé : le menu et le déroulé de cuisine sont enregistrés.", "Plan validated: the menu and the cooking schedule are saved."),
}

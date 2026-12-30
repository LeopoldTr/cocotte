import { short } from "../commun.ts"
import { point, t } from "../messages.ts"
import type { Texte } from "../messages.ts"

// Les étapes d'une recette qui ne tiennent pas (bc/autonomie.ts, bc/cuisson.ts) et le remplacement d'un plat du plan (bc/remplacement.ts)
export const etapes = {
  doseTrop: (i: number, dose: string, unite: string, cle: string, total: number, uniteTotal: string) =>
    t(
      `etapes.${i} : ${dose} ${unite} de ${cle} alors que la recette n'en apporte que ${total} ${uniteTotal} ; une étape ne sert que sa recette`,
      `etapes.${i}: ${point(dose)} ${unite} of ${cle} although the recipe only provides ${total} ${uniteTotal}; a step only serves its own recipe`,
    ),
  doseIntruse: (i: number, dose: string, unite: string, cle: string) =>
    t(`etapes.${i} : ${dose} ${unite} de ${cle}, absent des ingrédients de la recette`, `etapes.${i}: ${point(dose)} ${unite} of ${cle}, which isn't among the recipe's ingredients`),
  jamaisCite: (cle: string) =>
    t(`ingredients : ${cle} n'apparaît dans aucune étape ni dans le jour J`, `ingredients: ${cle} doesn't appear in any step or in the serving-day notes`),
  microOndes: (i: number) =>
    t(
      `etapes.${i} : cuisson au micro-ondes ; cuis au four, à la poêle, à la casserole ou à la vapeur, le micro-ondes ne sert qu'à réchauffer au jour J`,
      `etapes.${i}: cooking in the microwave; cook in the oven, in a pan, in a saucepan or by steaming, the microwave is only for reheating on the serving day`,
    ),
  commencee: (nom: string) => t(`${nom} est commencée : une de ses étapes est cochée`, `${nom} has been started: one of its steps is ticked`),
  partagee: (nom: string) =>
    t(`${nom} partage une préparation avec un autre plat : revalide la sélection pour la changer`, `${nom} shares a preparation with another dish: confirm the selection again to change it`),
  planTropAncien: () => t("plan trop ancien : revalide la sélection avant d'échanger des repas", "plan too old: confirm the selection again before swapping meals"),
  pasMemesPersonnes: (a: Texte, b: Texte) => t(`${a.fr} et ${b.fr} ne réunissent pas les mêmes personnes`, `${a.en} and ${b.en} don't bring the same people together`),
  neSeCongelePas: (nom: string, jours: number) => t(`${nom} ne se garde que ${jours} j au frigo et ne se congèle pas`, `${nom} keeps only ${jours} d in the fridge and can't be frozen`),
  congelationChange: (nom: string, avant: number, apres: number) =>
    t(
      `${nom} : l'échange change ce qui part au congélateur (${short(avant)} → ${short(apres)} portions) ; modifie la sélection pour replanifier`,
      `${nom}: the swap changes what goes in the freezer (${point(short(avant))} → ${point(short(apres))} portions); edit the selection to replan`,
    ),
  repasPasse: (r: Texte) => t(`${r.fr} est passé : ce repas ne change plus`, `${r.en} is over: this meal no longer changes`),
  platMange: (nom: string) => t(`${nom} a déjà été mangé : il ne change plus`, `${nom} was already eaten: it no longer changes`),
  soirMange: (nom: string) => t(`${nom} a déjà été mangé : son jour de cuisine ne change plus`, `${nom} was already eaten: its cooking day no longer changes`),
  repasServi: () => t("ce repas a déjà un plat pour tout le monde", "everyone already has a dish at this meal"),
  choixAValider: () => t("des choix attendent d'être validés cette semaine : valide-les d'abord", "some choices for this week are waiting to be confirmed: confirm them first"),
  tropTardPourCuisiner: () => t("trop tard pour cuisiner ce repas", "too late to cook for this meal"),
  dejaAuPlan: (nom: string) => t(`${nom} est déjà au plan`, `${nom} is already in the plan`),
}

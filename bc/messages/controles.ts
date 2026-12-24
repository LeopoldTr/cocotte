import { num, short } from "../commun.ts"
import { point, t } from "../messages.ts"
import type { Texte } from "../messages.ts"

const s = (n: number) => (n >= 2 ? "s" : "")
const eur = (n: number) => t(`${num(n)} €`, `€${point(num(n))}`)

// Ce qu'on relit avant de valider (bc/controles.ts) : un titre et un détail par contrôle
export const msgControles = {
  repas: { titre: () => t("Repas couverts", "Meals covered"), detail: (servis: number, total: number) => t(`${servis}/${total} repas`, `${servis}/${total} meals`), manque: (liste: Texte) => t(`manque ${liste.fr}`, `missing ${liste.en}`) },
  budget: { titre: () => t("Budget", "Budget"), detail: (paye: number, max: number) => t(`${eur(paye).fr} / ${eur(max).fr}`, `${eur(paye).en} / ${eur(max).en}`) },
  duree: { titre: () => t("Durée de la session", "Session length"), detail: (duree: string, max: string) => t(`≈ ${duree} en batch / ${max} max`, `≈ ${duree} batched / ${max} max`) },
  congelateur: {
    titre: () => t("Congélateur", "Freezer"),
    rien: () => t("rien à congeler", "nothing to freeze"),
    aCongeler: (n: number) => t(`${short(n)} portion${s(n)} à congeler`, `${point(short(n))} portion${s(n)} to freeze`),
    placeInconnue: (portions: Texte) => t(`${portions.fr} (place du congélateur à renseigner dans Foyer)`, `${portions.en} (fill in the freezer space under Household)`),
    place: (portions: Texte, place: number) => t(`${portions.fr} / place pour ${place}`, `${portions.en} / room for ${place}`),
  },
  materiel: { titre: () => t("Matériel", "Equipment"), aucun: () => t("aucun ustensile repéré dans les étapes", "no utensil spotted in the steps") },
  allergenes: {
    titre: () => t("Allergènes", "Allergens"),
    aucun: () => t("aucun repéré dans les recettes", "none spotted in the recipes"),
    rappel: () => t("le contrôle ne voit pas tout, lis toujours la recette et l'étiquette", "the check can miss things, always read the recipe and the label"),
    etiquettes: (n: number) => t(`${n} article${n >= 2 ? "s emballés" : " emballé"} à vérifier sur l'étiquette`, `${n} packaged item${s(n)} to check on the label`),
  },
  equilibre: {
    titre: () => t("Équilibre", "Balance"),
    pasDePoisson: () => t("pas de poisson", "no fish"),
    pasDeLegumineuses: () => t("pas de légumineuses", "no legumes"),
    tropSale: (plat: string, sel: number) => t(`${plat} trop salé (${num(sel, 1)} g de sel par portion)`, `${plat} too salty (${point(num(sel, 1))} g of salt per portion)`),
    ok: () => t("poisson et légumineuses au menu, sel dans les repères", "fish and legumes on the menu, salt within limits"),
  },
}

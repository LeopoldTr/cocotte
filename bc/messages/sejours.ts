import { ALLERGENE_NOM } from "../regimes.ts"
import type { Allergene } from "../types.ts"
import { t } from "../messages.ts"
import type { Texte } from "../messages.ts"
import { motifs } from "./regimes.ts"

const repas = (n: number) => t(`${n} repas`, `${n} meal${n === 1 ? "" : "s"}`)
const entre = (de: Texte, a: Texte) => (de.fr === a.fr ? t(de.fr, `${de.en}`) : t(`de ${de.fr} à ${a.fr}`, `from ${de.en} to ${a.en}`))

// Ce que l'API et l'assistant disent des séjours
export const sejours = {
  finAvantDebut: () => t("fin : le dernier repas vient après le premier", "fin: the last meal comes after the first one"),
  tropLong: () => t("fin : un séjour dure 92 jours au plus", "fin: a trip lasts 92 days at most"),
  dejaPasse: () => t("fin : ce séjour est déjà passé", "fin: this trip is already over"),
  depuisLaMaison: () => t("un séjour se prévoit depuis la maison, pas depuis un autre séjour", "plan a trip from your home, not from another trip"),
  estUneMaison: () => t("des séjours partent de ce foyer : il reste une maison, sans dates", "trips start from this household: it stays a home, without dates"),
  pasDeMaison: () => t("ce foyer est ta seule maison : crée ou rejoins ta maison avant de lui donner des dates", "this household is your only home: create or join your home before giving it dates"),
  pasUnSejour: () => t("ce foyer n'a pas de dates : ce n'est pas un séjour", "this household has no dates: it is not a trip"),
  dejaRelie: () => t("tu as déjà une autre fiche dans ce foyer", "you already have another profile in this household"),
  personneIci: () => t("personne n'est là cette semaine : ni repas ni courses à prévoir", "nobody is there this week: no meals or shopping to plan"),
  allergieDeLaMaison: (nom: string, allergenes: Allergene[]) => {
    const noms = allergenes.map((a) => motifs.allergene(a, ALLERGENE_NOM[a]))
    return t(`l'allergie de ${nom} vient de sa maison (${noms.map((x) => x.fr).join(", ")}) : elle se retire là-bas`, `${nom}'s allergy comes from home (${noms.map((x) => x.en).join(", ")}): remove it there`)
  },
  enMoins: (nom: string, n: number, de: Texte, a: Texte) => t(`${nom} ne sera pas là : ${repas(n).fr} en trop, ${entre(de, a).fr}`, `${nom} won't be there: ${repas(n).en} too many, ${entre(de, a).en}`),
  enPlus: (nom: string, n: number, de: Texte, a: Texte) => t(`${nom} sera là : ${repas(n).fr} à prévoir, ${entre(de, a).fr}`, `${nom} will be there: ${repas(n).en} to plan, ${entre(de, a).en}`),
}

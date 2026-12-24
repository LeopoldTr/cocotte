import type { Dates, Etat, Repas } from "../sejours.ts"
import { t } from "../messages.ts"
import type { Texte } from "../messages.ts"

const repas = (r: Repas): Texte => t(`${r.jour} ${r.moment}`, `${r.jour} ${r.moment === "midi" ? "lunch" : "dinner"}`)
const dates = (d: Dates): Texte => t(`du ${repas(d.debut).fr} au ${repas(d.fin).fr}`, `from ${repas(d.debut).en} to ${repas(d.fin).en}`)
const ETATS: Record<Etat, Texte> = { a_venir: t("à venir", "upcoming"), en_cours: t("en cours", "under way"), fini: t("fini", "over"), annule: t("annulé", "cancelled") }

// Ce que les outils des séjours répondent à l'assistant (server/mcp-sejours.ts)
export const mcpSejours = {
  maison: () => t("maison", "home"),
  sejour: (s: Dates & { etat: Etat }) => t(`séjour ${dates(s).fr}, ${ETATS[s.etat].fr}`, `trip ${dates(s).en}, ${ETATS[s.etat].en}`),
  ici: () => t("son prochain repas", "their next meal"),
  foyerInconnu: (nom: string, foyers: string[]) => t(`« ${nom} » ne désigne pas un seul foyer. Foyers : ${foyers.join(", ")}.`, `"${nom}" does not match exactly one household. Households: ${foyers.join(", ")}.`),
  personneInconnue: (nom: string, noms: string[]) => t(`« ${nom} » ne désigne pas une seule personne de la maison : ${noms.join(", ")}.`, `"${nom}" does not match exactly one person at home: ${noms.join(", ")}.`),
  maisonSansDates: () => t("ce foyer est une maison, sans dates à changer", "this household is a home, it has no dates to change"),
  prevu: () => t("Séjour prévu :", "Trip planned:"),
  change: () => t("Séjour modifié.", "Trip updated."),
  annule: () => t("Séjour annulé.", "Trip cancelled."),
  chevauche: (qui: string, nom: string | null, d: Dates) => t(`${qui} a déjà un séjour ${dates(d).fr}${nom ? ` (${nom})` : ""} : celui qui commence le plus tard compte.`, `${qui} already has a trip ${dates(d).en}${nom ? ` (${nom})` : ""}: the one starting later counts.`),
  semaineChangee: (foyer: string, semaine: string) => t(`${foyer}, semaine ${semaine}, déjà validée et inchangée :`, `${foyer}, week ${semaine}, already validated and left as is:`),
  rienDeValide: () => t("Aucune semaine validée n'est touchée.", "No validated week is affected."),
  dansLeFoyer: (nom: string) => t(`Foyer : ${nom}.`, `Household: ${nom}.`),
  absences: (noms: string[]) => t(`Absents une partie de la semaine : ${noms.join(", ")}.`, `Away for part of the week: ${noms.join(", ")}.`),
  changements: () => t("Changé à table depuis la validation (le menu, lui, n'a pas bougé) :", "Changed at the table since validation (the menu itself did not move):"),
  avantDepart: (depart: Repas) => t(`À finir, congeler ou emporter avant le départ (${repas(depart).fr}) :`, `To finish, freeze or take before leaving (${repas(depart).en}):`),
  plat: (nom: string, parts: number, date: string) => t(`${nom}, ${parts} portion${parts >= 2 ? "s" : ""}, jusqu'au ${date}`, `${nom}, ${parts} portion${parts === 1 ? "" : "s"}, until ${date}`),
  article: (nom: string, date: string) => t(`${nom}, jusqu'au ${date}`, `${nom}, until ${date}`),
}

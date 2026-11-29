import { isoWeek } from "./calendrier.ts"
import { round2 } from "./commun.ts"
import type { Menu } from "./types.ts"

// L'objectif du mois : chaque semaine planifiée tient dans son budget, d'après la dépense réelle saisie après les courses.
export type SemaineBilan = { semaine: string; menu: Menu | null; budget: number; depense_reelle: number | null }
export type Etat = "sans_menu" | "a_renseigner" | "dans_budget" | "hors_budget"
export type Bilan = { semaine: string; etat: Etat; budget: number; depense: number | null }
export type BilanMois = { mois: string; objectif: number; dans_budget: number; a_renseigner: number; marge: number; semaines: Bilan[] }

const etatDe = (w: SemaineBilan): Etat => {
  if (w.depense_reelle == null) return "a_renseigner"
  return w.depense_reelle <= w.budget ? "dans_budget" : "hors_budget"
}

export function bilan(w: SemaineBilan | undefined, semaine: string): Bilan {
  if (!w?.menu) return { semaine, etat: "sans_menu", budget: 0, depense: null }
  return { semaine, etat: etatDe(w), budget: w.budget, depense: w.depense_reelle }
}

// les semaines d'un mois sont celles dont le lundi y tombe : 4 ou 5, c'est l'objectif
export function semainesDuMois(mois: string) {
  const [y, m] = mois.split("-").map(Number)
  const lundis = Array.from({ length: 31 }, (_, i) => new Date(Date.UTC(y, m - 1, i + 1))).filter((d) => d.getUTCMonth() === m - 1 && d.getUTCDay() === 1)
  return lundis.map(isoWeek)
}

// marge : budget moins dépense, cumulé sur les semaines renseignées (négative quand le mois déborde)
export function bilanMois(mois: string, semaines: SemaineBilan[]): BilanMois {
  const parSemaine = new Map(semaines.map((w) => [w.semaine, w]))
  const bilans = semainesDuMois(mois).map((s) => bilan(parSemaine.get(s), s))
  const renseignees = bilans.filter((b) => b.depense != null)
  return {
    mois,
    objectif: bilans.length,
    dans_budget: bilans.filter((b) => b.etat === "dans_budget").length,
    a_renseigner: bilans.filter((b) => b.etat === "a_renseigner").length,
    marge: round2(renseignees.reduce((t, b) => t + b.budget - (b.depense ?? 0), 0)),
    semaines: bilans,
  }
}

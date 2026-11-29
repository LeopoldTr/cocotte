import { round2 } from "./commun.ts"

// Les prix du catalogue sont des moyennes : le ratio dépense réelle / coût estimé des dernières semaines recale les estimations du foyer.
export type SemaineCalibrage = { estime: number | null | undefined; depense: number | null }
export type Calibrage = { facteur: number; semaines: number }

const FENETRE = 6
const MINIMUM = 2
const [PLANCHER, PLAFOND] = [0.7, 1.5]

export function mediane(xs: number[]): number {
  const t = [...xs].sort((a, b) => a - b)
  const m = Math.floor(t.length / 2)
  return t.length % 2 ? t[m] : (t[m - 1] + t[m]) / 2
}

const complete = (w: SemaineCalibrage): w is { estime: number; depense: number } => Math.min(w.estime ?? 0, w.depense ?? 0) > 0

// semaines : de la plus récente à la plus ancienne ; la médiane ignore une semaine de courses exceptionnelle, le plafond un mauvais calcul
export function calibrage(semaines: SemaineCalibrage[]): Calibrage {
  const ratios = semaines
    .filter(complete)
    .map((w) => w.depense / w.estime)
    .slice(0, FENETRE)
  if (ratios.length < MINIMUM) return { facteur: 1, semaines: ratios.length }
  return { facteur: round2(Math.min(PLAFOND, Math.max(PLANCHER, mediane(ratios)))), semaines: ratios.length }
}

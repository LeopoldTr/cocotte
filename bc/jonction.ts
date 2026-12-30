import { premierCreneau, present, repasDe } from "./sejours.ts"
import type { Habitue } from "./sejours.ts"

// Un nouveau jour de cuisine décale le plan suivant : il commence avant la fin du précédent, ou plusieurs jours après.
// deja_prevus : ses premiers jours, que le plan d'avant sert encore ; jours_vides : les jours sans plan entre les deux, encore à venir

export type Jonction = { deja_prevus: number; jours_vides: { du: string; au: string } | null }
// le dernier plan validé avant cette semaine
export type Precedente = { semaine: string; depart: number }

const AUCUNE: Jonction = { deja_prevus: 0, jours_vides: null }

export function jonction(avant: Precedente | undefined, semaine: string, depart: number, habitues: Habitue[], prochain: number): Jonction {
  // une semaine sautée entre les deux n'a rien à expliquer
  if (!avant || premierCreneau(semaine, 1) - premierCreneau(avant.semaine, 1) !== 14) return AUCUNE
  const [debut, fin] = [premierCreneau(semaine, depart), premierCreneau(avant.semaine, avant.depart) + 14]
  const lundi = premierCreneau(semaine, 1)
  const mange = (c: number) => habitues.some((h) => h.repas[(((c - lundi) % 14) + 14) % 14] && present(h.presence, c))
  const vides = Array.from({ length: Math.max(0, debut - fin) }, (_, i) => fin + i).filter((c) => c >= prochain && mange(c))
  return { deja_prevus: Math.max(0, fin - debut) / 2, jours_vides: vides.length ? { du: repasDe(vides[0]).jour, au: repasDe(vides.at(-1) as number).jour } : null }
}

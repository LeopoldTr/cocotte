import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import type { Menu, Plat } from "./types.ts"

type Calendrier = Pick<Menu, "semaine" | "depart" | "decalage">

// Le jour de la session : la veille du jour 1 ; un ancien plan commence lundi, decalage jours après la session
export const jourDeSession = (m: Calendrier) =>
  new Date((m.depart ? debutDuPlan(m.semaine, m.depart).getTime() : mondayOf(m.semaine).getTime() - (m.decalage ?? 0) * DAY) - DAY)

// La date du jour j du plan ; un ancien plan sans depart commence lundi
export const dateDuJourDuPlan = (m: Pick<Menu, "semaine" | "depart">, j: number) => new Date((m.depart ? debutDuPlan(m.semaine, m.depart) : mondayOf(m.semaine)).getTime() + (j - 1) * DAY)

// Le jour où un plat est cuisiné : le soir de son jour de cuisson ; sinon la session, ou la veille du premier repas servi si la session était déjà passée
export function dateDeCuisson(m: Calendrier & Pick<Menu, "premier_jour">, p: Pick<Plat, "jour_cuisson">): Date {
  if (p.jour_cuisson) return dateDuJourDuPlan(m, p.jour_cuisson)
  const session = jourDeSession(m)
  if (!m.premier_jour) return session
  const veille = dateDuJourDuPlan(m, m.premier_jour - 1)
  return veille > session ? veille : session
}

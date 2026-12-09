import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import type { Menu, Plat } from "./types.ts"

// Le jour de la session : la veille du jour 1 ; un ancien plan commence lundi, decalage jours après la session
export const jourDeSession = (m: Pick<Menu, "semaine" | "depart" | "decalage">) =>
  new Date((m.depart ? debutDuPlan(m.semaine, m.depart).getTime() : mondayOf(m.semaine).getTime() - (m.decalage ?? 0) * DAY) - DAY)

// La date du jour j du plan ; un ancien plan sans depart commence lundi
const dateDuJourDuPlan = (m: Pick<Menu, "semaine" | "depart">, j: number) => new Date((m.depart ? debutDuPlan(m.semaine, m.depart) : mondayOf(m.semaine)).getTime() + (j - 1) * DAY)

// Le jour où un plat est cuisiné : le soir de son jour de cuisson, sinon la session
export const dateDeCuisson = (m: Pick<Menu, "semaine" | "depart" | "decalage">, p: Pick<Plat, "jour_cuisson">) => (p.jour_cuisson ? dateDuJourDuPlan(m, p.jour_cuisson) : jourDeSession(m))

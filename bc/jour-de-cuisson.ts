import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import type { Menu, Plat } from "./types.ts"

// Le jour de la session : la veille du jour 1 ; un ancien plan commence lundi, decalage jours après la session
export const jourDeSession = (m: Pick<Menu, "semaine" | "depart" | "decalage">) =>
  new Date((m.depart ? debutDuPlan(m.semaine, m.depart).getTime() : mondayOf(m.semaine).getTime() - (m.decalage ?? 0) * DAY) - DAY)

// Le jour où un plat est cuisiné, seule règle à étendre quand un plat pourra l'être un autre soir ; aujourd'hui la session pour tous
export const dateDeCuisson = (m: Pick<Menu, "semaine" | "depart" | "decalage">, _p: Pick<Plat, "id">) => jourDeSession(m)

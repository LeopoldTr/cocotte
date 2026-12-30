import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import type { Menu, Plat } from "./types.ts"

type Calendrier = Pick<Menu, "semaine" | "depart" | "decalage">

// Le jour de la session : la veille du jour 1 ; un ancien plan commence lundi, decalage jours après la session ; négatif, la session se fait plus tard, la veille du premier repas à servir
export const jourDeSession = (m: Calendrier) =>
  new Date((m.depart ? debutDuPlan(m.semaine, m.depart) : mondayOf(m.semaine)).getTime() - (1 + (m.decalage ?? 0)) * DAY)

// La date du jour j du plan ; un ancien plan sans depart commence lundi
export const dateDuJourDuPlan = (m: Pick<Menu, "semaine" | "depart">, j: number) => new Date((m.depart ? debutDuPlan(m.semaine, m.depart) : mondayOf(m.semaine)).getTime() + (j - 1) * DAY)

// Le jour du plan où une semaine planifiée en cours de route cuisine ses plats de session : celui de son premier repas si c'est un dîner, la veille si c'est un déjeuner
export const jourDeRattrapage = (m: Pick<Menu, "premier_repas">) => m.premier_repas && m.premier_repas.jour - Number(m.premier_repas.moment === "midi")

// Le jour du plan où ce plat a été cuisiné, ou le sera à part de la session
export const jourDuPlat = (p: Pick<Plat, "jour_cuisson" | "cuit">) => p.cuit ?? (p.jour_cuisson || undefined)

// Le jour où un plat est cuisiné : le soir de son jour de cuisson ; sinon la session, ou le rattrapage d'une semaine dont la session était déjà passée
export function dateDeCuisson(m: Calendrier & Pick<Menu, "premier_repas">, p: Pick<Plat, "jour_cuisson" | "cuit">): Date {
  const jour = jourDuPlat(p)
  if (jour !== undefined) return dateDuJourDuPlan(m, jour)
  const session = jourDeSession(m)
  const j = jourDeRattrapage(m)
  if (j === undefined) return session
  const rattrapage = dateDuJourDuPlan(m, j)
  return rattrapage > session ? rattrapage : session
}

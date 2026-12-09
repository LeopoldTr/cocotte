import { DAY, DAYS } from "./commun.ts"
import { t } from "./messages.ts"
import type { Menu, Moment } from "./types.ts"

const PARIS = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit", day: "2-digit" })

// Le jour civil à Paris pour un instant donné : le serveur tourne en Docker (TZ probablement UTC), le foyer est en France.
function parisYMD(d: Date): [number, number, number] {
  const parts = PARIS.formatToParts(d)
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value)
  return [get("year"), get("month"), get("day")]
}

// La date AAAA-MM-JJ du jour à Paris
export const jourParis = (d: Date) => parisYMD(d).map((n, i) => String(n).padStart(i ? 2 : 4, "0")).join("-")

function isoWeekOfUTC(t: Date): string {
  t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7))
  const y = t.getUTCFullYear()
  const week = Math.ceil(((t.getTime() - Date.UTC(y, 0, 1)) / DAY + 1) / 7)
  return `${y}-W${String(week).padStart(2, "0")}`
}

export function isoWeek(d: Date): string {
  const [y, m, day] = parisYMD(d)
  return isoWeekOfUTC(new Date(Date.UTC(y, m - 1, day)))
}

export function targetWeek(today: Date): string {
  const [y, m, day] = parisYMD(today)
  const d = new Date(Date.UTC(y, m - 1, day))
  const dow = d.getUTCDay()
  d.setUTCDate(d.getUTCDate() + (dow === 6 ? 2 : dow === 0 ? 1 : 0))
  return isoWeekOfUTC(d)
}

export function mondayOf(week: string): Date {
  const [y, w] = week.split("-W").map(Number)
  const jan4 = Date.UTC(y, 0, 4)
  return new Date(jan4 - ((new Date(jan4).getUTCDay() || 7) - 1) * DAY + (w - 1) * 7 * DAY)
}

export const decalerSemaine = (semaine: string, delta: number) => isoWeekOfUTC(new Date(mondayOf(semaine).getTime() + delta * 7 * DAY))

// La semaine qu'ouvre l'app (targetWeek de app/lib/core/weeks.dart) : celle du plan qui contient le jour dans 3 jours, donc la suivante dès 2 jours avant sa session
export function semaineCible(today: Date, depart: number): string {
  const [y, m, day] = parisYMD(today)
  const d = new Date(Date.UTC(y, m - 1, day + 3))
  const jour = (((d.getUTCDay() || 7) - depart + 7) % 7) + 1
  return isoWeekOfUTC(new Date(d.getTime() + (4 - jour) * DAY))
}

// Le jour 1 du plan de la semaine W (date UTC) : le premier jour depart (1 lundi … 7 dimanche) tel que son jour 4 tombe dans W, comme la règle ISO
export function debutDuPlan(semaine: string, depart: number): Date {
  const vendredi = mondayOf(semaine).getTime() - 3 * DAY
  return new Date(vendredi + ((depart - 5 + 7) % 7) * DAY)
}

// Le nom du jour j du plan (1 = lendemain de la session) ; un ancien menu sans depart commence lundi
export const nomDuJour = (m: Pick<Menu, "depart">, jour: number) => DAYS[((((m.depart ?? 1) + jour - 2) % 7) + 7) % 7 + 1]

// Le jour du plan d'un jour de la semaine (1 lundi … 7 dimanche) quand le plan commence le jour depart
export const jourDuPlan = (depart: number, jourSemaine: number) => ((jourSemaine - depart + 7) % 7) + 1

// Le jour de la semaine (1 lundi … 7 dimanche) du jour j d'un plan qui commence le jour depart
export const jourDeLaSemaine = (depart: number, jour: number) => ((depart + jour - 2) % 7) + 1

const DAYS_EN = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
export const nomDuJourT = (m: Pick<Menu, "depart">, jour: number) => {
  const i = ((((m.depart ?? 1) + jour - 2) % 7) + 7) % 7 + 1
  return t(DAYS[i], DAYS_EN[i])
}
export const momentT = (moment: Moment) => t(moment, moment === "midi" ? "lunch" : "dinner")

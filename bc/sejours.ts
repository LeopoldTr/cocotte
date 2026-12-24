import { debutDuPlan, jourParis, semaineCible } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import type { Mangeur, Moment } from "./types.ts"

// Un repas daté, au jour du lieu où il se prend : jamais converti d'un fuseau à l'autre
export type Repas = { jour: string; moment: Moment }
export type Dates = { debut: Repas; fin: Repas }
export type Sejour = Dates & { id: string }
export type Etat = "a_venir" | "en_cours" | "fini" | "annule"

// Les repas numérotés à la suite, deux par jour
export const creneauDe = (r: Repas) => (Date.parse(`${r.jour}T00:00:00Z`) / DAY) * 2 + Number(r.moment === "soir")
export const repasDe = (c: number): Repas => ({ jour: new Date(Math.floor(c / 2) * DAY).toISOString().slice(0, 10), moment: c % 2 ? "soir" : "midi" })

const PARIS = new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Paris", hour: "2-digit", hourCycle: "h23" })
// Le jour et l'heure à Paris, ou là où est le téléphone quand il dit son décalage (minutes à ajouter à UTC)
function ici(now: Date, decalage?: number): { jour: string; heure: number } {
  if (decalage === undefined) return { jour: jourParis(now), heure: Number(PARIS.formatToParts(now).find((x) => x.type === "hour")?.value) }
  const la = new Date(now.getTime() + decalage * 60_000)
  return { jour: la.toISOString().slice(0, 10), heure: la.getUTCHours() }
}
export const jourIci = (now: Date, decalage?: number) => ici(now, decalage).jour
// Le prochain repas pas encore passé : midi passe à 14 h, le soir à 21 h
export function prochainCreneau(now: Date, decalage?: number): number {
  const { jour, heure } = ici(now, decalage)
  return creneauDe({ jour, moment: "midi" }) + Number(heure >= 14) + Number(heure >= 21)
}

const contient = (d: Dates, c: number) => creneauDe(d.debut) <= c && c <= creneauDe(d.fin)
export const seChevauchent = (a: Dates, b: Dates) => creneauDe(a.debut) <= creneauDe(b.fin) && creneauDe(b.debut) <= creneauDe(a.fin)

export function etatDe(d: Dates & { annule: boolean }, prochain: number): Etat {
  if (d.annule) return "annule"
  if (prochain > creneauDe(d.fin)) return "fini"
  return contient(d, prochain) ? "en_cours" : "a_venir"
}

// Le séjour où l'on mange ce repas : s'ils se chevauchent, celui qui commence le plus tard (un week-end pendant de longues vacances)
export const sejourDu = <S extends Sejour>(sejours: S[], c: number): S | undefined =>
  sejours.filter((s) => contient(s, c)).sort((a, b) => creneauDe(b.debut) - creneauDe(a.debut) || (a.id < b.id ? 1 : -1))[0]

// Où une personne mange : ici est le séjour du foyer (null : une maison), ailleurs ses autres séjours
export type Presence = { ici: Sejour | null; ailleurs: Sejour[] }
export const present = ({ ici, ailleurs }: Presence, c: number) => sejourDu(ici ? [ici, ...ailleurs] : ailleurs, c)?.id === ici?.id

// Le créneau du jour 1 midi du plan d'une semaine
export const premierCreneau = (semaine: string, depart: number) => (debutDuPlan(semaine, depart).getTime() / DAY) * 2
// Le créneau de la case i de la semaine type (0 : lundi midi) dans le plan qui commence le jour depart
const creneauCase = (semaine: string, depart: number, i: number) => premierCreneau(semaine, depart) + ((i - (depart - 1) * 2 + 14) % 14)

export type Habitue = Mangeur & { presence: Presence }

const sansPresence = ({ presence: _, ...m }: Habitue): Mangeur => m
// Les convives d'une semaine : chacun aux repas où il est là. Celui qui n'y mange pas du tout garde ses allergies (les boîtes et les ustensiles restent), pas ses goûts.
export function convivesDe(habitues: Habitue[], semaine: string, depart: number): Mangeur[] {
  return habitues.flatMap((h) => {
    const m = sansPresence(h)
    const repas = m.repas.map((r, i) => (r && present(h.presence, creneauCase(semaine, depart, i)) ? r : null))
    if (repas.some(Boolean)) return [{ ...m, repas }]
    return m.allergenes.length ? [{ ...m, repas, regime: "omnivore" as const, sans_porc: false, exclus: [], a_eviter: [] }] : []
  })
}

// Personne n'est là à ce repas alors que quelqu'un y mange d'habitude quelque part dans la semaine
export const vide = (habitues: Habitue[], c: number) => habitues.length > 0 && habitues.every((h) => !present(h.presence, c))

// Au retour d'une absence de tous, le premier repas servi : la cuisine se fait alors, pas à la session où il n'y avait personne
export function premierServi(habitues: Habitue[], semaine: string, depart: number, debut: number): number {
  const base = premierCreneau(semaine, depart)
  let i = debut
  while (i < 14 && vide(habitues, base + i)) i++
  return i < 14 ? i : debut
}

export type Absents = { jour: number; moment: Moment; noms: string[]; vide: boolean }
// Les repas de la semaine où il manque quelqu'un qui y mange d'habitude ; jour : celui du plan
export function absentsDe(habitues: Habitue[], semaine: string, depart: number): Absents[] {
  const base = premierCreneau(semaine, depart)
  return Array.from({ length: 14 }, (_, i) => {
    const noms = habitues.filter((h) => h.repas[((depart - 1) * 2 + i) % 14] && !present(h.presence, base + i)).map((h) => h.nom)
    return { jour: Math.floor(i / 2) + 1, moment: repasDe(base + i).moment, noms, vide: vide(habitues, base + i) }
  }).filter((x) => x.noms.length || x.vide)
}

// La semaine dont le plan contient ce jour (semaineCible regarde trois jours plus loin)
export const semaineDuJour = (jour: string, depart: number) => semaineCible(new Date(Date.parse(`${jour}T12:00:00Z`) - 3 * DAY), depart)
// Celle que prépare l'app : dans un séjour, jamais avant sa première semaine ni après la dernière
export function semaineAPreparer(now: Date, depart: number, sejour: Dates | null): string {
  const cible = semaineCible(now, depart)
  if (!sejour) return cible
  const [premiere, derniere] = [semaineDuJour(sejour.debut.jour, depart), semaineDuJour(sejour.fin.jour, depart)]
  if (cible < premiere) return premiere
  return cible > derniere ? derniere : cible
}
// Le budget réglé vaut pour une semaine pleine ; un séjour qui tient dans un seul plan (sept jours depuis l'arrivée) n'en dépense que ses repas
export const budgetDuPlan = (parSemaine: number, sejour: Dates | null) => {
  const plein = Math.round(parSemaine * 100) / 100
  if (!sejour) return plein
  const [debut, fin] = [creneauDe(sejour.debut), creneauDe(sejour.fin)]
  return fin < creneauDe({ jour: sejour.debut.jour, moment: "midi" }) + 14 ? Math.max(1, Math.round((parSemaine * (fin - debut + 1)) / 14)) : plein
}
// Le jour de session d'un séjour : la veille de l'arrivée, pour que son plan parte du premier jour
export const sessionDuSejour = (d: Dates) => ((new Date(`${d.debut.jour}T00:00:00Z`).getUTCDay() || 7) + 5) % 7 + 1

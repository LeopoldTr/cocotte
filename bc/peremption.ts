import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { lignesConnues } from "./catalogue.ts"
import { DAY } from "./commun.ts"
import type { Catalog, Item, Menu, Reference } from "./types.ts"

// Les achats non entamés ; bc/conservation.ts garde les plats cuisinés

// Jours qu'un article se garde depuis l'achat : sa durée propre, sinon celle de son rayon, sinon la plus courte (rayon inconnu)
export const gardeAchat = (it: Pick<Item, "rayon" | "garde_achat">, ref: Pick<Reference, "garde_achat">) =>
  it.garde_achat ?? ref.garde_achat[it.rayon] ?? Math.min(...Object.values(ref.garde_achat))

const iso = (t: number) => new Date(t).toISOString().slice(0, 10)
const ajouter = (date: string, jours: number) => iso(Date.parse(`${date}T00:00:00Z`) + jours * DAY)

// La date AAAA-MM-JJ du jour j du plan ; un ancien plan sans depart commence lundi
const dateDuJour = (m: Pick<Menu, "semaine" | "depart">, j: number) => iso((m.depart ? debutDuPlan(m.semaine, m.depart) : mondayOf(m.semaine)).getTime() + (j - 1) * DAY)

export type Repas = { premier: string; dernier: string }

// Le premier et le dernier repas servant chaque article (clé du catalogue), prépas partagées comprises
export function repasDesArticles(m: Menu, cat: Catalog): Map<string, Repas> {
  const dates = new Map<string, string[]>()
  for (const p of m.plats) {
    const jours = p.jours.map((j) => dateDuJour(m, j))
    for (const { key } of lignesConnues(m, p, cat)) dates.set(key, [...(dates.get(key) ?? []), ...jours])
  }
  return new Map([...dates].flatMap(([key, ds]) => (ds.length ? [[key, { premier: ds.reduce(plusTot), dernier: ds.reduce(plusTard) }] as const] : [])))
}
const plusTot = (a: string, b: string) => (a < b ? a : b)
const plusTard = (a: string, b: string) => (a > b ? a : b)

// Acheté le jour achat, l'article tient-il jusqu'au premier repas qui l'utilise, et à partir de quel jour l'acheter
export function fraicheur(achat: string, premier: string, garde: number) {
  const des = ajouter(premier, -garde)
  return { se_garde: achat >= des, acheter_des: des }
}

// La date lue sur l'emballage tombe avant le dernier repas qui utilise l'article
export const peremptionCourte = (peremption: string, repas: Repas | undefined) => !!repas && peremption < repas.dernier

// au-delà d'un mois de garde, la date de l'emballage ne vaut pas d'être notée
const PERISSABLE = 30

export type Conservation = { garde_jours: number | null; premier_repas: string | null; dernier_repas: string | null; se_garde: boolean; acheter_des: string | null; perissable: boolean }

// Ce que chaque ligne de courses dit de sa conservation pour des courses faites le jour achat ; une ligne sans repas se garde
export function conservationDesCourses<L extends { nom: string }>(lignes: L[], o: { repas: Map<string, Repas>; cat: Catalog; ref: Pick<Reference, "garde_achat">; achat: string }): (L & Conservation)[] {
  return lignes.map((l) => {
    const it = o.cat[l.nom]
    const r = o.repas.get(l.nom)
    if (!it || !r) return { ...l, garde_jours: it ? gardeAchat(it, o.ref) : null, premier_repas: null, dernier_repas: null, se_garde: true, acheter_des: null, perissable: false }
    const garde = gardeAchat(it, o.ref)
    return { ...l, garde_jours: garde, premier_repas: r.premier, dernier_repas: r.dernier, ...fraicheur(o.achat, r.premier, garde), perissable: garde <= PERISSABLE }
  })
}

import { momentT, nomDuJourT } from "./calendrier.ts"
import { DAY, EPS } from "./commun.ts"
import { garde, ageAuJour } from "./conservation.ts"
import { sejours as msg } from "./messages/sejours.ts"
import { t } from "./messages.ts"
import type { Texte } from "./messages.ts"
import { creneauDe, premierCreneau, repasDe, vide } from "./sejours.ts"
import type { Habitue, Repas } from "./sejours.ts"
import type { Catalog, Mangeur, Menu, Report } from "./types.ts"

const rang = (jour: number, moment?: string) => (jour - 1) * 2 + Number(moment === "soir")

const servisDe = (p: Menu["plats"][number]) => p.jours.map((jour, k) => ({ jour, moment: p.repas?.[k], mangeurs: p.mangeurs?.[k] ?? [] }))
// Les repas où le plan compte chaque personne, servie ou non ; un ancien plan sans mangeurs n'en dit rien
function comptes(m: Menu): Map<string, Set<number>> | null {
  if (m.plats.some((p) => !p.mangeurs)) return null
  const servis = [...m.plats.flatMap(servisDe), ...(m.non_couverts ?? [])].flatMap((r) => r.mangeurs.map((id) => ({ id, i: rang(r.jour, r.moment) })))
  return new Map(servis.map(({ id }) => [id, new Set(servis.filter((x) => x.id === id).map((x) => x.i))]))
}

const nomRepas = (m: Menu, i: number): Texte => {
  const [jour, moment] = [nomDuJourT(m, Math.floor(i / 2) + 1), momentT(i % 2 ? "soir" : "midi")]
  return t(`${jour.fr} ${moment.fr}`, `${jour.en} ${moment.en}`)
}

export type Changement = { nom: string; en_moins: number; en_plus: number; textes: Texte[] }
// Ce qui a changé à table depuis la validation, à partir du créneau debut : le plan, lui, n'a pas bougé
export function changements(m: Menu, convives: Mangeur[], noms: Map<string, string>, debut: number): Changement[] {
  const avant = comptes(m)
  if (!avant) return []
  const depart = m.depart ?? 1
  const apres = new Map(convives.map((p) => [p.id, new Set(p.repas.flatMap((r, i) => (r ? [(i - (depart - 1) * 2 + 14) % 14] : [])))]))
  const sans = (a: Set<number> = new Set(), b: Set<number> = new Set()) => [...a].filter((i) => i >= debut && !b.has(i)).sort((x, y) => x - y)
  return [...new Set([...avant.keys(), ...apres.keys()])].flatMap((id) => {
    const nom = noms.get(id)
    if (!nom) return []
    const [moins, plus] = [sans(avant.get(id), apres.get(id)), sans(apres.get(id), avant.get(id))]
    const dire = (xs: number[], phrase: typeof msg.enMoins) => (xs.length ? [phrase(nom, xs.length, nomRepas(m, xs[0]), nomRepas(m, xs[xs.length - 1]))] : [])
    const textes = [...dire(moins, msg.enMoins), ...dire(plus, msg.enPlus)]
    return textes.length ? [{ nom, en_moins: moins.length, en_plus: plus.length, textes }] : []
  })
}

type Article = { nom: string; derniere_cuisson: string | null; garde_jours: number | null }
export type AvantDepart = {
  depart: Repas
  // le premier repas de retour ; tout ce qui périme avant est à finir
  retour: Repas
  plats: { nom: string; parts: number; jusqu_au: string; congelable: boolean }[]
  articles: { nom: string; quantite: string | null; jusqu_au: string }[]
}

// La prochaine fois que la maison se vide, pendant ce plan ou juste après, et le retour
function absence(habitues: Habitue[], base: number, prochain: number): [number, number] | null {
  const premier = Math.max(base, prochain)
  if (vide(habitues, premier - 1)) return null
  const depart = Array.from({ length: Math.max(0, base + 16 - premier) }, (_, i) => premier + i).find((c) => vide(habitues, c))
  if (depart === undefined) return null
  let retour = depart
  while (vide(habitues, retour)) retour++
  return [depart, retour]
}

const plusJours = (jour: string, n: number) => new Date(Date.parse(`${jour}T00:00:00Z`) + n * DAY).toISOString().slice(0, 10)

type Frigo = {
  menu: Menu
  rapport: Pick<Report, "planning" | "restes"> & { courses: Article[] }
  coches: { nom: string; peremption: string | null }[]
  achat: string
  habitues: Habitue[]
  prochain: number
  catalogue: Catalog
}

// Les parts prévues au frais entre les deux créneaux, et le jour jusqu'où le plat tient
function platsPerdus({ menu, rapport, catalogue }: Frigo, base: number, [depart, retour]: [number, number]): AvantDepart["plats"] {
  const servis = rapport.planning.flatMap((j) => j.repas.map((r) => ({ ...r, creneau: base + rang(j.jour, r.moment ?? "midi") })))
  const perdus = servis.filter((r) => !r.congele && r.creneau >= depart && r.creneau < retour)
  return menu.plats.flatMap((p) => {
    const parts = perdus.filter((r) => r.id === p.id).reduce((s, r) => s + r.parts, 0)
    // au jour 1 du plan, le plat a déjà cet âge : le reste de sa garde donne sa date limite
    const jusqu_au = plusJours(repasDe(base).jour, garde(p, catalogue) - ageAuJour(p, 1, menu))
    return parts > EPS ? [{ nom: p.nom, parts, jusqu_au, congelable: p.congelable }] : []
  })
}

// la date lue sur le paquet, sinon la garde habituelle ; ce qui se garde sans limite n'en a pas
const datesLimites = (peremption: string | null | undefined, achat: string, garde_jours: number | null) => (peremption ? [peremption] : garde_jours === null ? [] : [plusJours(achat, garde_jours)])

// Les achats cochés, encore au frigo au départ, qui ne tiendront pas jusqu'au retour
function achatsPerdus({ rapport, coches, achat }: Frigo, [depart, retour]: [number, number]): AvantDepart["articles"] {
  const restes = new Map(rapport.restes.map((r) => [r.nom, r.quantite]))
  const dates = new Map(coches.map((c) => [c.nom, c.peremption]))
  const jourDepart = repasDe(depart).jour
  // cuisiné avant le départ sans rien laisser : il n'est plus au frigo
  const fini = (l: Article) => !restes.has(l.nom) && l.derniere_cuisson !== null && l.derniere_cuisson < jourDepart
  return rapport.courses.filter((l) => dates.has(l.nom) && !fini(l)).flatMap(({ nom, garde_jours }) =>
    datesLimites(dates.get(nom), achat, garde_jours).filter((jour) => creneauDe({ jour, moment: "soir" }) < retour).map((jusqu_au) => ({ nom, quantite: restes.get(nom) ?? null, jusqu_au })),
  )
}

// Ce qui reste au frigo quand tout le monde part : les parts prévues pendant l'absence et les achats cochés qui ne tiendront pas jusqu'au retour
export function avantDepart(o: Frigo): AvantDepart | null {
  const base = premierCreneau(o.menu.semaine, o.menu.depart ?? 1)
  const a = absence(o.habitues, base, o.prochain)
  if (!a) return null
  const [plats, articles] = [platsPerdus(o, base, a), achatsPerdus(o, a)]
  return plats.length + articles.length ? { depart: repasDe(a[0]), retour: repasDe(a[1]), plats, articles } : null
}

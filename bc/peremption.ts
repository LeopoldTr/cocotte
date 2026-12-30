import { lignesConnues } from "./catalogue.ts"
import { DAY } from "./commun.ts"
import { dateDeCuisson, dateDuJourDuPlan, jourDeSession, jourDuPlat } from "./jour-de-cuisson.ts"
import { mentionsSession } from "./mentions.ts"
import type { Catalog, Item, Menu, Plat, Reference } from "./types.ts"

// Les achats non entamés ; bc/conservation.ts garde les plats cuisinés

// Jours qu'un article se garde depuis l'achat : sa durée propre, sinon celle de son rayon, sinon la plus courte (rayon inconnu)
export const gardeAchat = (it: Pick<Item, "rayon" | "garde_achat">, ref: Pick<Reference, "garde_achat">) =>
  it.garde_achat ?? ref.garde_achat[it.rayon] ?? Math.min(...Object.values(ref.garde_achat))

const iso = (t: number) => new Date(t).toISOString().slice(0, 10)
const ajouter = (date: string, jours: number) => iso(Date.parse(`${date}T00:00:00Z`) + jours * DAY)

// La date AAAA-MM-JJ du jour j du plan
const dateDuJour = (m: Pick<Menu, "semaine" | "depart">, j: number) => iso(dateDuJourDuPlan(m, j).getTime())

const plusTard = (a: string, b: string) => (a > b ? a : b)

const cle = (plat: string, article: string) => `${plat}\u0000${article}`

// Les articles qu'un plat n'ajoute que le jour même : nommés par son jour_j, par aucune étape de la session (sans session, tout y est cuisiné)
function ajoutsDuJour(m: Menu, cat: Catalog, ref: Reference): Set<string> {
  if (!m.session?.length) return new Set()
  const nommes = (session: Menu["session"] & {}) =>
    new Set(mentionsSession({ ...m, session }, cat, ref).flatMap((ms, i) => session[i].pour.flatMap((id) => ms.flatMap((x) => (x.sorti ? [cle(id, x.sorti)] : [])))))
  const enSession = nommes(m.session)
  const jourJ = nommes(m.plats.flatMap((p) => (p.jour_j ? [{ texte: p.jour_j, min: 0, pour: [p.id] }] : [])))
  return new Set([...jourJ].filter((k) => !enSession.has(k)))
}

// dates : chaque jour où l'article sert, dans l'ordre ; achats : la date au plus tôt de chaque achat (fenetres) ;
// fins : le dernier jour de chaque fenêtre, que la péremption de son achat doit atteindre (limiteDe)
export type Cuissons = { premiere: string; derniere: string; dates: string[]; achats: string[]; fins: string[] }

// Les jours de cuisson regroupés pour qu'un seul achat tienne de la première à la dernière de chaque groupe, du plus tôt au plus tard
export function fenetres(dates: string[], garde: number): string[][] {
  const groupes: string[][] = []
  for (const d of dates) {
    const g = groupes.at(-1)
    if (g && d <= ajouter(g[0], garde)) g.push(d)
    else groupes.push([d])
  }
  return groupes
}

// Pour chaque article (clé du catalogue), les jours où il sert cru : la cuisson de ses plats, prépas partagées comprises,
// ou le repas lui-même pour un ajout du jour J ; et les achats qu'il lui faut, chacun tenant sa garde
export function cuissonsDesArticles(m: Menu, cat: Catalog, ref: Reference): Map<string, Cuissons> {
  const duJour = ajoutsDuJour(m, cat, ref)
  const dates = new Map<string, string[]>()
  for (const [key, ds] of m.plats.flatMap((p) => joursDuPlat(m, p, cat, duJour))) dates.set(key, [...(dates.get(key) ?? []), ...ds])
  return new Map([...dates].map(([key, ds]) => [key, cuissons([...new Set(ds)].sort(), gardeAchat(cat[key], ref))]))
}

// Les jours triés d'un article et sa garde : ses achats et la péremption à atteindre
export function cuissons(dates: string[], garde: number): Cuissons {
  const fs = fenetres(dates, garde)
  return { premiere: dates[0], derniere: dates.at(-1) as string, dates, achats: fs.map((f) => ajouter(f.at(-1) as string, -garde)), fins: fs.map((f) => f.at(-1) as string) }
}

// Le dernier jour où acheter pour un plat : sa cuisson. Une semaine planifiée en cours de route peut l'être le matin même de son premier déjeuner :
// ses achats vont jusqu'à ce jour-là, la veille est peut-être passée. Jamais avant que la semaine soit validée : on ne cuisine pas avant d'avoir le menu
const dernierAchat = (m: Menu, p: Plat) => {
  const cuisson = plusTard(iso(dateDeCuisson(m, p).getTime()), m.valide_le ?? "")
  return m.premier_repas && jourDuPlat(p) === undefined ? plusTard(cuisson, dateDuJour(m, m.premier_repas.jour)) : cuisson
}

// chaque article du plat et ses jours : la cuisson du plat, ou ses repas pour un ajout du jour J
function joursDuPlat(m: Menu, p: Plat, cat: Catalog, duJour: Set<string>): [string, string[]][] {
  const cuit = [dernierAchat(m, p)]
  const repas = p.jours.map((j) => dateDuJour(m, j))
  return lignesConnues(m, p, cat).map(({ key }) => [key, duJour.has(cle(p.id, key)) ? repas : cuit])
}
// Le dernier jour où l'on cuisine pour la semaine : des courses plus tard ne nourrissent plus la session
export const derniereCuisson = (m: Menu) => m.plats.map((p) => dernierAchat(m, p)).reduce(plusTard, "")

// Sans date choisie, les courses se font le dernier jour habituel des courses (1 lundi … 7 dimanche) jusqu'à la session incluse, comme dateDesCourses
// de app/lib/core/weeks.dart ; sans jour habituel ni session, aujourd'hui ; jamais avant le jour où la semaine a été validée
export const achatParDefaut = (m: Menu | null, jourCourses: number | null, aujourdhui: string) => (m && jourCourses ? jourDesCourses(m, jourCourses) : aujourdhui)

// Le jour où ces courses se font, pour demander ensuite la dépense ; sans jour habituel, celui de la session
export function jourDesCourses(m: Menu, jourCourses: number | null): string {
  const session = jourDeSession(m)
  const jour = session.getUTCDay() || 7
  return plusTard(iso(session.getTime() - ((jour - (jourCourses ?? jour) + 7) % 7) * DAY), m.valide_le ?? "")
}

// Une date saisie (courses, emballage) reste dans la plage du calendrier de l'application : un an en arrière, trois en avant
export const plageDesDates = (aujourdhui: string) => ({ min: ajouter(aujourdhui, -365), max: ajouter(aujourdhui, 3 * 365) })

// Des courses faites le jour achat : à partir de quand acheter (le premier achat), et si elles tiennent tout.
// Elles ne tiennent pas quand il reste un achat à faire après elles, ou quand une cuisson les précède (cuisson_avant_courses : la première de ces cuissons).
// La date des courses passée, ce qui manque encore s'achète aujourd'hui au plus tôt : une date déjà atteinte n'est plus « plus tard ».
export function fraicheur(achat: string, c: Pick<Cuissons, "premiere" | "achats">, aujourdhui = achat) {
  const avant = c.premiere < achat ? c.premiere : null
  const achats = aujourdhui > achat ? [...new Set(c.achats.map((d) => plusTard(d, aujourdhui)))] : c.achats
  return { se_garde: !avant && plusTard(achat, aujourdhui) >= (c.achats.at(-1) as string), acheter_des: achats[0], achats, cuisson_avant_courses: avant }
}

// Le jour qu'un emballage acheté aux courses doit atteindre : la fin de la première fenêtre que ces courses servent encore, la première sans date
const limiteDe = (c: Pick<Cuissons, "fins">, courses: string | null) => (courses ? (c.fins.find((f) => f >= courses) ?? c.fins.at(-1)) : c.fins[0]) as string

// La date lue sur l'emballage tombe avant cette limite : cuit puis congelé, il n'a plus à tenir jusqu'au repas
export const peremptionCourte = (peremption: string, c: Cuissons | undefined, courses: string | null = null) => !!c && peremption < limiteDe(c, courses)

// au-delà d'un mois de garde, la date de l'emballage ne vaut pas d'être notée
const PERISSABLE = 30

export type Conservation = {
  garde_jours: number | null
  premiere_cuisson: string | null
  derniere_cuisson: string | null
  se_garde: boolean
  acheter_des: string | null
  // la date au plus tôt de chaque achat, plusieurs quand un seul ne tient pas de la première à la dernière cuisson ; vide sans cuisson
  achats: string[]
  // une cuisson qui précède la date des courses (séjour où l'on refait les courses en route) : la ligne ne compte pas comme se gardant
  cuisson_avant_courses: string | null
  // la péremption lue sur l'emballage doit atteindre ce jour (peremptionCourte)
  limite_peremption: string | null
  perissable: boolean
}

// Ce que chaque ligne de courses dit de sa conservation pour des courses faites le jour achat ; une ligne sans cuisson se garde
export function conservationDesCourses<L extends { nom: string }>(
  lignes: L[],
  o: { cuissons: Map<string, Cuissons>; cat: Catalog; ref: Pick<Reference, "garde_achat">; achat: string; aujourdhui?: string },
): (L & Conservation)[] {
  return lignes.map((l) => {
    const it = o.cat[l.nom]
    const c = o.cuissons.get(l.nom)
    if (!it || !c) return { ...l, garde_jours: it ? gardeAchat(it, o.ref) : null, premiere_cuisson: null, derniere_cuisson: null, se_garde: true, acheter_des: null, achats: [], cuisson_avant_courses: null, limite_peremption: null, perissable: false }
    const garde = gardeAchat(it, o.ref)
    return { ...l, garde_jours: garde, premiere_cuisson: c.premiere, derniere_cuisson: c.derniere, ...fraicheur(o.achat, c, o.aujourdhui), limite_peremption: limiteDe(c, o.achat), perissable: garde <= PERISSABLE }
  })
}

import { EPS, round2 } from "./commun.ts"
import { ageAuJour, garde } from "./conservation.ts"
import { ecarts } from "./regimes.ts"
import { structurer } from "./etapes.ts"
import type { Catalog, Line, Mangeur, Menu, Moment, Plat, Step } from "./types.ts"

// créneau i du plan : 0 = jour 1 midi (le lendemain de la session), 13 = jour 7 soir
const creneau = (i: number): { jour: number; moment: Moment } => ({ jour: Math.floor(i / 2) + 1, moment: i % 2 ? "soir" : "midi" })

// Les repas de la semaine type (14 cases du lundi midi au dimanche soir) lus dans l'ordre du plan, qui commence le jour depart
const tourner = <T>(repas: T[], depart = 1): T[] => repas.map((_, i) => repas[((depart - 1) * 2 + i) % 14])

// le nombre de parts à table à chaque créneau à servir
const tables = (personnes: Pick<Mangeur, "part" | "repas">[], debut: number, depart: number) =>
  Array.from({ length: 14 }, (_, i) => personnes.reduce((s, p) => s + (tourner(p.repas, depart)[i] ? p.part : 0), 0))
    .slice(debut)
    .filter((n) => n > 0)
const courante = (creneaux: number[]) => [...Map.groupBy(creneaux, (n) => n)].sort(([a, xs], [b, ys]) => ys.length - xs.length || b - a)[0]?.[0] ?? 1

// les multiples de portions à essayer : le pas affiché, et deux repas exacts quand une demi-part le fait arrondir (4,5 parts → 5 et 9)
export function pasPossibles(personnes: Pick<Mangeur, "part" | "repas">[], debut = 0, depart = 1): number[] {
  const table = courante(tables(personnes, debut, depart))
  return [...new Set([Math.max(1, Math.round(table)), ...(Number.isInteger(table) ? [] : [table * 2])])]
}

// Ce qu'il faut cuisiner du créneau debut au jour 7 soir, le besoin le plus fréquent d'un créneau (le pas des portions : couple 2, deux adultes et deux enfants 3) et le nombre de repas à servir
export function besoins(personnes: Pick<Mangeur, "part" | "repas">[], debut = 0, depart = 1): { objectif: number; pas: number; creneaux: number } {
  const creneaux = tables(personnes, debut, depart)
  const courant = courante(creneaux)
  return { objectif: Math.max(1, Math.round(creneaux.reduce((s, n) => s + n, 0))), pas: Math.max(1, Math.round(courant)), creneaux: creneaux.length }
}

// L'objectif réparti par multiples du pas, sans rester en dessous : 20 portions, 4 recettes, pas 2 → 6, 6, 4, 4
export function repartir(objectif: number, n: number, pas: number): number[] {
  const unites = Math.ceil(objectif / pas)
  return Array.from({ length: n }, (_, i) => Math.max(1, Math.floor(unites / n) + (i < unites % n ? 1 : 0)) * pas)
}

export type Choix = {
  id: string
  nom: string
  description?: string
  cuisine: string
  portions: number
  choisies: number
  ingredients: Line[]
  frigo_jours: number
  congelable: boolean
  froid?: boolean
  etapes?: { texte: string; min: number }[]
  rangement?: string
  jour_j?: string
  // jour du plan où la recette est cuisinée pour le dîner, au lieu de la session
  jour_cuisson?: number
  // déjà cuisiné : le jour du plan où il l'a été
  cuit?: number
}
// le créneau du dîner d'un jour du plan
const diner = (jour: number) => (jour - 1) * 2 + 1
// Le premier repas servi d'un plan qui ne part pas du jour 1 midi, ni juste après les jours du plan d'avant (deja)
const premierRepas = (debut: number, deja: number) => (debut > deja * 2 && debut < 14 ? { premier_repas: creneau(debut) } : {})
const dejaPrevus = (o: { deja_prevus?: number }) => o.deja_prevus ?? 0
// les plats qui conviennent, ou tous s'il n'y en a aucun
const prefere = (xs: number[], ok: (k: number) => boolean) => (xs.some(ok) ? xs.filter(ok) : xs)
const ordre = (a: number[], b: number[]) => a.map((x, j) => x - b[j]).find((x) => x !== 0) ?? 0

// Sert les portions choisies créneau par créneau, de debut au jour 7 soir, chacun pour sa part et seulement ce qu'il peut manger.
// À chaque créneau, le plat qui nourrit le plus de monde d'abord, puis celui qui ne peut plus attendre ; avec des soirs de cuisson, celui qui ne peut plus attendre, puis celui cuisiné ce soir ou la veille, puis le plus de monde.
// À égalité, un autre que le précédent, celui qui se garde le moins.
// La dernière recette qu'une personne peut manger lui est réservée : un végétarien n'impose pas le dahl à toute la famille, puis n'en manque.
// deja_prevus : ses premiers jours sont encore au plan d'avant ; il se cuisine la veille du premier jour qu'il sert.
// Une recette à jour de cuisson n'est servie qu'à partir du dîner de ce jour, d'abord à ce dîner puis au déjeuner du lendemain.
export function planifier(o: { semaine: string; budget: number; choix: Choix[]; personnes: Mangeur[]; debut: number; deja_prevus?: number; depart: number; catalogue: Catalog }): Menu {
  const { choix } = o
  const personnes = o.personnes.map((p) => ({ ...p, repas: tourner(p.repas, o.depart) }))
  const ks = choix.map((_, k) => k)
  const reste = choix.map((c) => c.choisies)
  const gardes = choix.map((c) => garde(c, o.catalogue))
  const peut = personnes.map((p) => choix.map((c) => !ecarts(c.ingredients, [p], o.catalogue).some((x) => x.type === "exclu")))
  // une semaine planifiée en cours de route sert comme si tout était cuisiné à la session : plus prudent que la veille du premier repas (dateDeCuisson)
  const deja = dejaPrevus(o)
  const premier = premierRepas(o.debut, deja)
  const servable = (k: number, i: number) => i >= diner(choix[k].jour_cuisson ?? 0) && (choix[k].congelable || ageAuJour(choix[k], creneau(i).jour, { decalage: -deja }) <= gardes[k])
  const soirs = choix.some((c) => c.jour_cuisson)
  const attendu = (k: number, i: number) => !!choix[k].jour_cuisson && i - diner(choix[k].jour_cuisson as number) <= 1
  const services = choix.map(() => [] as { i: number; parts: number; mangeurs: string[] }[])
  const non_couverts: NonNullable<Menu["non_couverts"]> = []
  let precedent = -1
  for (let i = o.debut; i < 14; i++) {
    const seul = personnes.map((_, e) => {
      const xs = ks.filter((k) => reste[k] > EPS && peut[e][k])
      return xs.length === 1 ? xs[0] : -1
    })
    const reserve = ks.map((k) => personnes.reduce((s, p, e) => s + (seul[e] === k ? p.part * p.repas.slice(i).filter(Boolean).length : 0), 0))
    // ceux qui n'ont qu'un plat sont servis d'abord
    const table = personnes.flatMap((p, e) => (p.repas[i] ? [e] : [])).sort((a, b) => Number(seul[b] >= 0) - Number(seul[a] >= 0))
    if (!table.length) continue
    // un plat non congelable est urgent si les créneaux restants avant sa garde ne suffisent plus à le finir sans celui-ci
    const urgent = ks.map((k) => {
      let apres = 0
      for (let j = i + 1; j < 14 && servable(k, j); j++) apres += personnes.reduce((s, p, e) => s + (p.repas[j] && peut[e][k] ? p.part : 0), 0)
      return !choix[k].congelable && apres < reste[k] - EPS
    })
    const servis = new Set<number>()
    const ici: number[] = []
    for (;;) {
      const candidats = ks.filter((k) => reste[k] > EPS && servable(k, i))
      // jamais le même plat le midi et le soir d'un même jour ; à emporter sans micro-ondes, un plat froid
      const options = (e: number) => {
        const xs = prefere(
          candidats.filter((k) => peut[e][k] && reste[k] >= personnes[e].part - EPS),
          (k) => i % 2 === 0 || !services[k].some((s) => s.i === i - 1),
        )
        return personnes[e].repas[i] === "emporter" && !personnes[e].micro_ondes ? prefere(xs, (k) => !!choix[k].froid) : xs
      }
      const nourrit = (k: number) => {
        let r = reste[k]
        let libre = reste[k] - reserve[k]
        return table.filter((e) => {
          const part = personnes[e].part
          if (servis.has(e) || !options(e).includes(k) || r < part - EPS || (seul[e] !== k && libre < part - EPS)) return false
          r -= part
          if (seul[e] !== k) libre -= part
          return true
        })
      }
      // une semaine sans soir de cuisson garde l'ordre d'avant, à l'identique : nourrir le plus de monde passe devant l'urgence
      const priorite = (k: number, qui: number[]) => (soirs ? [Number(!urgent[k]), Number(!attendu(k, i)), -qui.length] : [-qui.length, Number(!urgent[k])])
      const cle = ({ k, qui }: { k: number; qui: number[] }) => [Number(!ici.includes(k)), ...priorite(k, qui), Number(k === precedent), gardes[k], Number(choix[k].congelable), k]
      const [meilleur] = candidats
        .map((k) => ({ k, qui: nourrit(k) }))
        .filter((x) => x.qui.length)
        .sort((a, b) => ordre(cle(a), cle(b)))
      if (!meilleur) break
      const { k, qui } = meilleur
      for (const e of qui) {
        servis.add(e)
        reste[k] -= personnes[e].part
        if (seul[e] === k) reserve[k] -= personnes[e].part
      }
      qui.sort((a, b) => a - b)
      services[k].push({ i, parts: qui.reduce((s, e) => s + personnes[e].part, 0), mangeurs: qui.map((e) => personnes[e].id) })
      ici.push(k)
    }
    if (ici.length) precedent = ici[0]
    const manque = table.filter((e) => !servis.has(e)).sort((a, b) => a - b)
    if (manque.length) non_couverts.push({ ...creneau(i), mangeurs: manque.map((e) => personnes[e].id) })
  }
  const plats: Plat[] = choix.map((c, k) => ({
    id: c.id,
    nom: c.nom,
    description: c.description,
    cuisine: c.cuisine,
    portions: c.choisies,
    jours: services[k].map((s) => creneau(s.i).jour),
    repas: services[k].map((s) => creneau(s.i).moment),
    parts: services[k].map((s) => s.parts),
    mangeurs: services[k].map((s) => s.mangeurs),
    frigo_jours: c.frigo_jours,
    congelable: c.congelable,
    froid: c.froid ?? false,
    ingredients: c.ingredients.map((l) => ({ ...l, qte: round2((l.qte * c.choisies) / c.portions) })),
    rangement: c.rangement,
    jour_j: c.jour_j,
    ...(c.jour_cuisson ? { jour_cuisson: c.jour_cuisson } : {}),
  }))
  // la session d'abord, puis les recettes du soir dans l'ordre de leur jour
  const session: Step[] = choix.toSorted((a, b) => (a.jour_cuisson ?? 0) - (b.jour_cuisson ?? 0)).flatMap((c) => (c.etapes ?? []).map((e) => ({ texte: e.texte, min: e.min, ...structurer(e.texte), pour: [c.id], fait: false })))
  return {
    semaine: o.semaine,
    params: { portions: choix.reduce((s, c) => s + c.choisies, 0), plats: plats.length, budget: o.budget },
    preparations: [],
    plats,
    session,
    non_couverts,
    decalage: 0 - deja,
    depart: o.depart,
    ...premier,
  }
}

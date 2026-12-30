import { creneau, partsDe, poser } from "./combler.ts"
import { round2 } from "./commun.ts"
import { avantCuisson } from "./conservation.ts"
import { est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import type { Choix } from "./planning.ts"
import { avecPlats } from "./remplacement.ts"
import { departDuPlan } from "./semaine.ts"
import type { Mangeur, Menu, Moment, Plat } from "./types.ts"

// Les repas que le foyer a arrangés à la main (échangés, ou remplis depuis leur jour) sont réservés à leur plat et à leurs mangeurs ; un nouveau plan sert le reste autour.

export type Refait<C extends Choix> = {
  choix: C[]
  personnes: Mangeur[]
  depart: number
  // le créneau du prochain repas (0 : jour 1 midi)
  debut: number
  peut: (par: C, mangeurs: string[]) => boolean
  planifie: (choix: C[], personnes: Mangeur[]) => Menu
}
type Service = { r: Repas; plat: string; parts: number; mangeurs: string[] }
type Tenu<C> = Service & { par: C }

const caseDe = (r: Repas, depart: number) => ((depart - 1) * 2 + creneau(r)) % 14

// un très vieux plan ne dit ni les parts ni les mangeurs
const lu = <T>(xs: T[] | undefined, k: number, sinon: T) => xs?.[k] ?? sinon
export const servicesDe = (p: Plat): Service[] =>
  p.jours.map((jour, k) => ({ r: { jour, moment: (p.repas as Moment[] | undefined)?.[k] as Moment }, plat: p.id, parts: lu(p.parts, k, 0), mangeurs: lu(p.mangeurs, k, []) }))

// ses mangeurs y mangent encore, pour la même part, un plat qu'ils peuvent manger et qui est cuisiné à temps
function tenable<C extends Choix>(x: Service, par: C, o: Refait<C>) {
  const la = (id: string) => o.personnes.some((p) => p.id === id && p.repas[caseDe(x.r, o.depart)])
  const memes = () => x.mangeurs.every(la) && partsDe(x.mangeurs, o.personnes) === x.parts
  return x.mangeurs.length > 0 && memes() && !avantCuisson(par, x.r.jour, x.r.moment) && o.peut(par, x.mangeurs)
}

const tenir = <C extends Choix>(xs: Service[], o: Refait<C>): Tenu<C>[] =>
  xs.flatMap((x) => o.choix.filter((c) => c.id === x.plat && tenable(x, c, o)).map((par) => ({ ...x, par })))

const comblesDe = (m: Menu) => m.plats.filter((p) => m.combles?.some((c) => c.plat === p.id))
// un plat comblé garde son seul repas tant que ses portions n'ont pas bougé
const combles = <C extends Choix>(avant: Menu, o: Refait<C>) => tenir(comblesDe(avant).flatMap(servicesDe), o).filter((x) => x.par.choisies === avant.plats.find((p) => p.id === x.plat)?.portions)

// le seul plat que quelqu'un peut manger lui reste : un autre ne le rejoint que s'il est dans le même cas
const seulPlat = <C extends Choix>(id: string, o: Refait<C>) => {
  const siens = o.choix.filter((c) => o.peut(c, [id]))
  return siens.length === 1 ? siens[0].id : null
}

// Qui s'ajoute à table, ou n'y avait pas de plat, partage le plat du repas échangé tant qu'il en reste : la table n'est pas coupée en deux.
function rejoints<C extends Choix>(x: Tenu<C>, libres: Mangeur[], o: Refait<C>, reste: number): Tenu<C> {
  const garde = o.personnes.some((p) => seulPlat(p.id, o) === x.plat)
  const autres = libres.filter((p) => o.peut(x.par, [p.id]) && (!garde || seulPlat(p.id, o) === x.plat))
  const parts = autres.reduce((n, p) => n + p.part, x.parts)
  if (parts - x.parts > reste) return x
  const ids = new Set([...x.mangeurs, ...autres.map((p) => p.id)])
  return { ...x, parts, mangeurs: o.personnes.filter((p) => ids.has(p.id)).map((p) => p.id) }
}

function rejoindre<C extends Choix>(xs: Tenu<C>[], avant: Menu, o: Refait<C>, reste: Map<string, number>): Tenu<C>[] {
  const tous = avant.plats.flatMap(servicesDe)
  const places = new Set(tous.flatMap((y) => y.mangeurs.map((id) => `${id} ${creneau(y.r)}`)))
  return xs.map((x) => {
    const i = creneau(x.r)
    // un repas passé garde ses mangeurs
    if (i < o.debut) return x
    const libres = o.personnes.filter((p) => p.repas[caseDe(x.r, o.depart)] && !places.has(`${p.id} ${i}`))
    const y = rejoints(x, libres, o, reste.get(x.plat) as number)
    reste.set(x.plat, (reste.get(x.plat) as number) - (y.parts - x.parts))
    for (const id of y.mangeurs) places.add(`${id} ${i}`)
    return y
  })
}

// les repas échangés, tant qu'il reste assez de portions du plat
function echanges<C extends Choix>(avant: Menu, o: Refait<C>, pris: Tenu<C>[]): Tenu<C>[] {
  // une semaine importée sans échange peut n'avoir aucun jour à lire
  if (!avant.echanges?.length) return []
  const reste = new Map(o.choix.map((c) => [c.id, c.choisies]))
  const services = avant.plats.filter((p) => !pris.some((x) => x.plat === p.id)).flatMap(servicesDe)
  const arranges = services.filter((x) => avant.echanges?.some((r) => est(r, x.r))).sort((a, b) => creneau(a.r) - creneau(b.r))
  const tenus = tenir(arranges, o).filter((x) => {
    const apres = (reste.get(x.plat) as number) - x.parts
    if (apres >= 0) reste.set(x.plat, apres)
    return apres >= 0
  })
  return rejoindre(tenus, avant, o, reste)
}

const somme = (xs: Service[]) => xs.reduce((n, x) => n + x.parts, 0)

// le même plat au même repas ne fait qu'un service
const reunir = (xs: Service[]) =>
  [...Map.groupBy(xs, (x) => creneau(x.r)).values()].map((ys) => ({ ...ys[0], parts: somme(ys), mangeurs: ys.flatMap((y) => y.mangeurs) })).sort((a, b) => creneau(a.r) - creneau(b.r))

// le plat retrouve ses portions entières et ses repas réservés, dans l'ordre de la semaine
function completer<C extends Choix>(p: Plat, xs: Tenu<C>[]): Plat {
  if (!xs.length) return p
  const c = xs[0].par
  const tous = reunir([...servicesDe(p), ...xs])
  return {
    ...p,
    portions: c.choisies,
    ingredients: c.ingredients.map((l) => ({ ...l, qte: round2((l.qte * c.choisies) / c.portions) })),
    jours: tous.map((x) => x.r.jour),
    repas: tous.map((x) => x.r.moment),
    parts: tous.map((x) => x.parts),
    mangeurs: tous.map((x) => x.mangeurs),
  }
}

function autour<C extends Choix>(seuls: Tenu<C>[], echanges: Tenu<C>[], o: Refait<C>): Menu {
  const tenus = [...seuls, ...echanges]
  const reserve = (id: string, i: number) => tenus.some((x) => x.mangeurs.includes(id) && caseDe(x.r, o.depart) === i)
  const personnes = o.personnes.map((p) => ({ ...p, repas: p.repas.map((x, i) => (reserve(p.id, i) ? null : x)) }))
  const du = (id: string) => echanges.filter((x) => x.plat === id)
  const choix = o.choix.filter((c) => !seuls.some((x) => x.plat === c.id)).map((c) => ({ ...c, choisies: c.choisies - somme(du(c.id)) }))
  const plan = o.planifie(choix, personnes)
  const entier = avecPlats(plan, plan.plats.map((p) => completer(p, du(p.id))))
  return seuls.reduce<Menu>((m, x) => poser(m, x.r, x.par, x.mangeurs, o.personnes, x.par.jour_cuisson ?? null), entier)
}

// Les plans à essayer, du plus fidèle à ce qui était arrangé au plan neuf ; si tout ne tient pas, sans les échanges d'un seul plat, puis sans aucun.
export function* plansFideles<C extends Choix>(avant: Menu | null, o: Refait<C>): Generator<Menu, undefined> {
  // un plan qui ne commence plus le même jour ne parle plus des mêmes repas
  if (!avant || departDuPlan(avant, 1) !== o.depart) return
  const seuls = combles(avant, o)
  const echangees = echanges(avant, o, seuls)
  const sans = [...new Set(echangees.map((x) => x.plat))].map((id) => echangees.filter((x) => x.plat !== id))
  for (const xs of [echangees, ...sans, []].filter((e) => e.length + seuls.length)) yield autour(seuls, xs, o)
}

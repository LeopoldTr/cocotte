import { partsDe, poser } from "./combler.ts"
import { round2 } from "./commun.ts"
import { avantCuisson } from "./conservation.ts"
import { creneau, est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { garderPasse, passesDe, quand, servicesDe, somme } from "./passe.ts"
import type { Service } from "./passe.ts"
import type { Choix } from "./planning.ts"
import { avecPlats } from "./plats.ts"
import { departDuPlan } from "./semaine.ts"
import type { Mangeur, Menu, Plat } from "./types.ts"

// Le passé reste (bc/passe.ts) et ses portions sont comptées.
// Les repas que le foyer a arrangés à la main (échangés, ou remplis depuis leur jour) sont réservés à leur plat et à leurs mangeurs ; un nouveau plan sert le reste autour.

export type Refait<C extends Choix> = {
  choix: C[]
  personnes: Mangeur[]
  depart: number
  // le créneau du prochain repas (0 : jour 1 midi) ; ceux d'avant sont passés
  debut: number
  peut: (par: C, mangeurs: string[]) => boolean
  planifie: (choix: C[], personnes: Mangeur[]) => Menu
}
type Tenu<C> = Service & { par: C }

const caseDe = (r: Repas, depart: number) => ((depart - 1) * 2 + creneau(r)) % 14

type Fige<C extends Choix> = { o: Refait<C>; passes: Tenu<C>[]; partis: string[] }

// Un plat déjà mangé reste cuisiné : au moins ce qui en a été servi, le jour où il l'a été. Retiré de la sélection, il ne garde que ses repas passés.
function figer<C extends Choix>(avant: Menu, o: Refait<C>): Fige<C> {
  const manges = new Map(avant.plats.map((p) => [p.id, { p, xs: passesDe(p, o.debut) }] as const).filter(([, { xs }]) => xs.length))
  const choix = o.choix.map((c) => {
    const m = manges.get(c.id)
    return m ? { ...c, choisies: Math.max(c.choisies, Math.ceil(somme(m.xs))), jour_cuisson: m.p.jour_cuisson } : c
  })
  const passes = choix.flatMap((par) => (manges.get(par.id)?.xs ?? []).map((x) => ({ ...x, par })))
  return { o: { ...o, choix }, passes, partis: [...manges.keys()].filter((id) => !choix.some((c) => c.id === id)) }
}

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
const combles = <C extends Choix>(avant: Menu, o: Refait<C>) => tenir(comblesDe(avant).flatMap(servicesDe).filter((x) => creneau(x.r) >= o.debut), o).filter((x) => x.par.choisies === avant.plats.find((p) => p.id === x.plat)?.portions)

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
    const libres = o.personnes.filter((p) => p.repas[caseDe(x.r, o.depart)] && !places.has(`${p.id} ${i}`))
    const y = rejoints(x, libres, o, reste.get(x.plat) as number)
    reste.set(x.plat, (reste.get(x.plat) as number) - (y.parts - x.parts))
    for (const id of y.mangeurs) places.add(`${id} ${i}`)
    return y
  })
}

// les repas échangés, tant qu'il reste assez de portions du plat
function echanges<C extends Choix>(avant: Menu, o: Refait<C>, pris: Tenu<C>[], passes: Tenu<C>[]): Tenu<C>[] {
  // une semaine importée sans échange peut n'avoir aucun jour à lire
  if (!avant.echanges?.length) return []
  const reste = new Map(o.choix.map((c) => [c.id, c.choisies - somme(passes.filter((x) => x.plat === c.id))]))
  const services = avant.plats.filter((p) => !pris.some((x) => x.plat === p.id)).flatMap(servicesDe)
  const arranges = services.filter((x) => creneau(x.r) >= o.debut && avant.echanges?.some((r) => est(r, x.r))).sort((a, b) => creneau(a.r) - creneau(b.r))
  const tenus = tenir(arranges, o).filter((x) => {
    const apres = (reste.get(x.plat) as number) - x.parts
    if (apres >= 0) reste.set(x.plat, apres)
    return apres >= 0
  })
  return rejoindre(tenus, avant, o, reste)
}

// le même plat au même repas ne fait qu'un service
export const reunir = (xs: Service[]) =>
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
    ...quand(tous),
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

// tous les arrangements, puis sans ceux d'un seul plat, puis sans aucun
const essais = <C extends Choix>(xs: Tenu<C>[]) => [xs, ...[...new Set(xs.map((x) => x.plat))].map((id) => xs.filter((x) => x.plat !== id)), []]

function autourDuPasse<C extends Choix>(avant: Menu, { o, passes, partis }: Fige<C>, sauf: string[], seuls: Tenu<C>[]): Menu[] {
  const fixes = seuls.length + passes.length + partis.length - sauf.length
  return essais(echanges(avant, o, seuls, passes))
    // sans rien à garder ni à oublier, c'est le plan neuf
    .filter((xs) => xs.length + fixes + sauf.length)
    .map((xs) => garderPasse(avant, autour(seuls, [...passes, ...xs], o), o.debut, sauf))
}

// tous les plats partis gardent leur passé, puis on en oublie le moins possible (interdits à qui vient d'arriver)
const oublis = (ids: string[]) => ids.reduce<string[][]>((xs, id) => [...xs, ...xs.map((x) => [...x, id])], [[]]).sort((a, b) => a.length - b.length)

// un plat rempli depuis son jour, qui ne tiendrait plus jusque-là, se sert ailleurs
const avecOuSans = <T>(xs: T[]) => (xs.length ? [xs, []] : [xs]).values()

// Les plans à essayer, du plus fidèle à ce qui était arrangé au plan neuf.
export function* plansFideles<C extends Choix>(avant: Menu | null, neuf: Refait<C>): Generator<Menu, undefined> {
  // un plan qui ne commence plus le même jour ne parle plus des mêmes repas
  if (!avant || departDuPlan(avant, 1) !== neuf.depart) return
  const fige = figer(avant, neuf)
  const seuls = combles(avant, fige.o)
  for (const sauf of oublis(fige.partis)) yield* avecOuSans(seuls).flatMap((xs) => autourDuPasse(avant, fige, sauf, xs))
}

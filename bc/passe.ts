import { round2 } from "./commun.ts"
import { creneau } from "./echange.ts"
import type { Repas } from "./echange.ts"
import type { Texte } from "./messages.ts"
import { avecPlats } from "./plats.ts"
import type { Menu, Moment, Plat, Step } from "./types.ts"

// La règle du passé, au seul endroit par où passent toutes les modifications d'un plan validé :
// un repas passé garde son plat et ses mangeurs, et ce qui y a été mangé ne se ressert pas.
// debut : le créneau du prochain repas du plan (0 : jour 1 midi) ; ceux d'avant sont passés

export type Service = { r: Repas; plat: string; parts: number; mangeurs: string[] }

// un très vieux plan ne dit ni les parts ni les mangeurs, une semaine importée pas toujours les jours
const lu = <T>(xs: T[] | undefined, k: number, sinon: T) => xs?.[k] ?? sinon
export const servicesDe = (p: Plat): Service[] =>
  ((p.jours as number[] | undefined) ?? []).map((jour, k) => ({ r: { jour, moment: (p.repas as Moment[] | undefined)?.[k] as Moment }, plat: p.id, parts: lu(p.parts, k, 0), mangeurs: lu(p.mangeurs, k, []) }))

export const quand = (xs: Service[]) => ({ jours: xs.map((x) => x.r.jour), repas: xs.map((x) => x.r.moment), parts: xs.map((x) => x.parts), mangeurs: xs.map((x) => x.mangeurs) })
export const somme = (xs: Service[]) => xs.reduce((n, x) => n + x.parts, 0)

// les repas passés de ce plat ; un vieux plan qui n'en dit pas tout ne se fige pas
const complet = (x: Service) => !!x.r.moment && x.parts > 0 && x.mangeurs.length > 0
export const passesDe = (p: Plat, debut: number) => servicesDe(p).filter((x) => complet(x) && creneau(x.r) < debut)
export const entame = (plats: Plat[], debut: number) => plats.some((p) => passesDe(p, debut).length > 0)

const reduit = (p: Plat, xs: Service[], portions: number): Plat => ({ ...p, ...quand(xs), portions, ingredients: p.ingredients.map((l) => ({ ...l, qte: round2((l.qte * portions) / p.portions) })) })

const cle = (plat: string, r: Repas) => `${creneau(r)} ${plat}`

// un plat ne prend pas un repas passé où il n'était pas : il y laisse les portions qu'il y aurait servies
function horsDuPasse(p: Plat, figes: Set<number>, avant: Set<string>): Plat {
  const xs = servicesDe(p)
  const gardes = xs.filter((x) => !figes.has(creneau(x.r)) || avant.has(cle(p.id, x.r)))
  if (gardes.length === xs.length) return p
  const pris = Math.ceil(somme(xs) - somme(gardes))
  return reduit(p, gardes, Math.max(Math.ceil(somme(gardes)), p.portions - pris))
}

// un plat parti de la semaine ne garde que ses repas passés, et ses étapes faites
const parti = (p: Plat, xs: Service[]): Plat => ({ ...reduit(p, xs, Math.ceil(somme(xs))), retire: true })
const faites = (avant: Menu, partis: Plat[], plats: Plat[]): Step[] =>
  (avant.session ?? []).filter((e) => e.fait && partis.some((p) => e.pour.includes(p.id)) && e.pour.every((id) => plats.some((p) => p.id === id)))

// une liste de repas du plan : son passé reste celui d'avant
const memePasse = <T extends Repas>(avant: T[] = [], apres: T[], debut: number) => [...avant.filter((r) => creneau(r) < debut), ...apres.filter((r) => creneau(r) >= debut)]
// un plan neuf n'a pas encore ces listes : bc/reprise.ts y remet les siennes
const listes = (avant: Menu, apres: Menu, debut: number) => ({
  ...(apres.echanges && { echanges: memePasse(avant.echanges, apres.echanges, debut) }),
  ...(apres.combles && { combles: memePasse(avant.combles, apres.combles, debut) }),
  // un repas mangé que la modification vide n'est pas à remplir ; un plan neuf ne parle que des repas à venir
  ...(apres.non_couverts && { non_couverts: apres.non_couverts.flatMap((x) => (creneau(x) < debut ? (avant.non_couverts ?? []).filter((y) => creneau(y) === creneau(x)) : [x])) }),
})

// Le plan changé, avec le passé de l'ancien. sauf : les plats partis qu'on ne garde pas, interdits à qui vient d'arriver
export function garderPasse(avant: Menu, apres: Menu, debut: number, sauf: string[] = []): Menu {
  if (!entame(avant.plats, debut)) return apres
  const figes = new Set(avant.plats.flatMap((p) => passesDe(p, debut)).map((x) => creneau(x.r)))
  const servis = new Set(avant.plats.flatMap(servicesDe).map((x) => cle(x.plat, x.r)))
  const presents = apres.plats.map((p) => horsDuPasse(p, figes, servis))
  const absents = avant.plats.filter((p) => !sauf.includes(p.id) && !presents.some((x) => x.id === p.id))
  const partis = absents.flatMap((p) => (passesDe(p, debut).length ? [parti(p, passesDe(p, debut))] : []))
  const plats = [...presents, ...partis]
  return { ...avecPlats(apres, plats), ...listes(avant, apres, debut), session: [...(apres.session ?? []), ...faites(avant, partis, plats)] }
}

// Un plat parti laisse son nom à la même recette, cuisinée à nouveau : ses repas mangés et ses étapes restent sous un autre.
function liberer(m: Menu, id: string | undefined): Menu {
  if (!m.plats.some((p) => p.id === id && p.retire)) return m
  let libre = `${id}:mange`
  while (m.plats.some((p) => p.id === libre)) libre += ":mange"
  const nomme = (x: string) => (x === id ? libre : x)
  return {
    ...m,
    plats: m.plats.map((p) => ({ ...p, id: nomme(p.id) })),
    session: m.session?.map((e) => ({ ...e, pour: e.pour.map(nomme) })),
    ...(m.combles ? { combles: m.combles.map((c) => ({ ...c, plat: nomme(c.plat) })) } : {}),
  }
}

type Change = { menu: Menu; erreurs: Texte[] }
// Une modification d'un plan validé (par : la recette qu'elle y met) ; refusée, le plan ne bouge pas
export function modifier(m: Menu, debut: number, par: string | undefined, change: (m: Menu) => Change): Change {
  const libre = liberer(m, par)
  const r = change(libre)
  return r.erreurs.length ? { menu: m, erreurs: r.erreurs } : { menu: garderPasse(libre, r.menu, debut), erreurs: [] }
}

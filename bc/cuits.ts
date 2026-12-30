import { jourParis } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import { creneau } from "./echange.ts"
import { dateDeCuisson, dateDuJourDuPlan, jourDeSession } from "./jour-de-cuisson.ts"
import { servicesDe } from "./passe.ts"
import type { Menu, Plat, Step } from "./types.ts"

// Les plats d'un plan validé qui sont déjà cuisinés : refaire le plan ne les rajeunit pas.

export const commence = (m: Menu, id: string) => !!m.session?.some((e) => e.fait && e.pour.includes(id))

// un très vieux plan ne dit ni les parts, ni les mangeurs, ni le moment : un jour passé suffit
const dejaServi = (p: Plat, debut: number) => servicesDe(p).some((x) => creneau({ jour: x.r.jour, moment: x.r.moment ?? "soir" }) < debut)

const jourDans = (m: Pick<Menu, "semaine" | "depart">, t: number) => Math.round((t - dateDuJourDuPlan(m, 1).getTime()) / DAY) + 1

// le jour prévu pour le cuisiner est fini : le prochain repas est celui d'un jour d'après
const jourFini = (m: Menu, p: Plat, debut: number) => debut >= jourDans(m, dateDeCuisson(m, p).getTime()) * 2

// sa cuisine est passée : un plat du même jour a déjà été mangé, ou le jour de la session est fini pour une semaine planifiée avant de commencer
function jourPasse(m: Menu, p: Plat, debut: number) {
  const memeJour = (t: number) => dateDeCuisson(m, p).getTime() === t
  return (!m.en_route && memeJour(jourDeSession(m).getTime()) && jourFini(m, p, debut)) || m.plats.some((x) => memeJour(dateDeCuisson(m, x).getTime()) && dejaServi(x, debut))
}

// un foyer qui n'y coche rien a cuisiné tout ce qui était prévu à cette cuisine (la session, ou le soir du plat), sauf un plat mis au plan après
const cuisineFaite = (m: Menu, p: Plat, debut: number) => !p.ajoute && jourPasse(m, p, debut) && !m.plats.some((x) => commence(m, x.id) && x.jour_cuisson === p.jour_cuisson)

// debut : le créneau du prochain repas, négatif avant le jour 1 du plan
export const dejaCuit = (m: Menu, p: Plat, debut: number) => !!p.remis || commence(m, p.id) || dejaServi(p, debut) || cuisineFaite(m, p, debut)

// Le jour où un plat a vraiment été cuisiné : une étape cochée avant le jour prévu dit qu'il l'a été plus tôt ; cochée plus d'une semaine avant, c'était pour voir
function cuisineLe(m: Menu, p: Plat): number {
  const coches = (m.session ?? []).flatMap((e) => (e.fait && e.le && e.pour.includes(p.id) ? [Date.parse(jourParis(new Date(e.le)))] : []))
  const prevu = dateDeCuisson(m, p).getTime()
  return Math.min(prevu, ...coches.filter((t) => t >= prevu - 7 * DAY))
}
// les plats dont une étape a été cochée avant le jour prévu comptent leur garde depuis ce jour-là
export const cuitsEnAvance = (m: Menu): Menu => ({ ...m, plats: m.plats.map((p) => (cuisineLe(m, p) < dateDeCuisson(m, p).getTime() ? { ...p, cuit: jourDans(m, cuisineLe(m, p)) } : p)) })

// le même repas, compté dans l'ancien plan
const chezLui = (avant: Menu, depart: number, debut: number) => debut + (jourDans(avant, dateDuJourDuPlan({ semaine: avant.semaine, depart }, 1).getTime()) - 1) * 2

// Pour chaque plat peut-être déjà cuisiné, son jour dans un plan qui commence le jour depart ; debut : le prochain repas de ce plan-là.
// Un plat mis au plan après la cuisine compte aussi depuis son jour prévu, une fois ce jour fini : rien ne dit qu'il a attendu.
export function joursCuits(avant: Menu | null, depart: number, debut: number): Map<string, number> {
  if (!avant) return new Map()
  const [apres, ici] = [{ semaine: avant.semaine, depart }, chezLui(avant, depart, debut)]
  const cuits = avant.plats.filter((p) => dejaCuit(avant, p, ici) || (p.ajoute && jourFini(avant, p, ici)))
  const partis = Object.entries(avant.partis ?? {}).map(([id, d]) => [id, jourDans(apres, Date.parse(d))] as const)
  return new Map([...partis, ...cuits.map((p) => [p.id, jourDans(apres, cuisineLe(avant, p))] as const)])
}

// un plat que l'ancien plan n'avait pas : cuisiné puis enlevé, il revient ; sinon il arrive peut-être après la cuisine
const nouveau = (cuit: boolean, tard: boolean): Pick<Plat, "remis" | "ajoute"> => (cuit ? { remis: true } : tard ? { ajoute: true } : {})
const arrivee = ({ remis, ajoute }: Pick<Plat, "remis" | "ajoute">) => ({ ...(remis ? { remis } : {}), ...(ajoute ? { ajoute } : {}) })
// ce qu'on sait d'un plat du nouveau plan : son jour s'il est cuisiné, et s'il est arrivé après la cuisine ; un soir choisi depuis passe devant
function su(avant: Menu, p: Plat, cuits: Map<string, number>, tard: boolean): Partial<Plat> {
  if (p.jour_cuisson) return {}
  const ancien = avant.plats.find((x) => x.id === p.id)
  return { ...(cuits.has(p.id) ? { cuit: cuits.get(p.id) } : {}), ...arrivee(ancien ?? nouveau(cuits.has(p.id), tard)) }
}

// le nouveau plan, où les plats déjà cuisinés gardent leur jour ; les autres se cuisinent au jour du nouveau plan
export function dejaCuits(avant: Menu | null, apres: Menu, debut: number): Menu {
  if (!avant) return apres
  const depart = apres.depart ?? 1
  const cuits = joursCuits(avant, depart, debut)
  const tard = chezLui(avant, depart, debut) >= jourDans(avant, jourDeSession(avant).getTime()) * 2
  return { ...apres, plats: apres.plats.map((p) => ({ ...p, ...su(avant, p, cuits, tard) })) }
}

// les étapes faites des plats que le nouveau plan n'a plus
const etapesParties = (avant: Menu, la: Map<string, Plat>): Step[] =>
  [...(avant.etapes_parties ?? []), ...(avant.session ?? []).filter((e) => e.fait)].filter((e) => !e.pour.some((id) => la.has(id)))

const cleEtape = (e: Step) => JSON.stringify([e.pour, e.texte])
// un plat qui revient retrouve ses étapes faites, avec qui les a faites et quand
function etapesRetrouvees(avant: Menu, apres: Menu, revenus: Set<string>): Step[] | undefined {
  const faites = Map.groupBy([...(avant.etapes_parties ?? []), ...(avant.session ?? [])].filter((e) => e.fait), cleEtape)
  return apres.session?.map((e) => {
    const faite = !e.fait && e.pour.every((id) => revenus.has(id)) ? faites.get(cleEtape(e))?.shift() : undefined
    return faite ? { ...e, fait: true, par: faite.par, le: faite.le } : e
  })
}

const actifs = (m: Menu) => new Map(m.plats.filter((p) => !p.retire).map((p) => [p.id, p]))
const iso = (t: number) => new Date(t).toISOString().slice(0, 10)

// Le plan changé se souvient des plats cuisinés qu'il n'a plus ; l'un d'eux remis au plan reprend son jour. debut : le prochain repas dans l'ancien plan
export function retenir(avant: Menu | null, apres: Menu, debut: number): Menu {
  if (!avant) return apres
  const [ici, la] = [actifs(avant), actifs(apres)]
  const partants = [...ici.values()].filter((p) => !la.has(p.id) && dejaCuit(avant, p, debut)).map((p) => [p.id, iso(cuisineLe(avant, p))])
  const connus: Record<string, string> = { ...avant.partis, ...Object.fromEntries(partants) }
  const revient = (p: Plat) => la.has(p.id) && !ici.has(p.id) && !!connus[p.id]
  // cuisiné à nouveau un soir choisi, il repart de zéro
  const revenus = new Set(apres.plats.filter((p) => revient(p) && !p.jour_cuisson).map((p) => p.id))
  const remettre = (p: Plat): Plat => (revenus.has(p.id) ? { ...p, cuit: jourDans(apres, Date.parse(connus[p.id])), remis: true, ajoute: undefined } : p)
  const { partis: _, etapes_parties: __, ...menu } = apres
  const partis = Object.fromEntries(Object.entries(connus).filter(([id]) => !la.has(id)))
  const parties = etapesParties(avant, la)
  return {
    ...menu,
    plats: apres.plats.map(remettre),
    session: etapesRetrouvees(avant, apres, revenus),
    ...(Object.keys(partis).length ? { partis } : {}),
    ...(parties.length ? { etapes_parties: parties } : {}),
  }
}

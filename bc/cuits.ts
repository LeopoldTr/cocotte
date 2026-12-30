import { jourParis } from "./calendrier.ts"
import { DAY } from "./commun.ts"
import { creneau } from "./echange.ts"
import { dateDeCuisson, dateDuJourDuPlan, jourDeSession } from "./jour-de-cuisson.ts"
import { servicesDe } from "./passe.ts"
import type { Menu, Plat } from "./types.ts"

// Les plats d'un plan validé qui sont déjà cuisinés : refaire le plan ne les rajeunit pas.

export const commence = (m: Menu, id: string) => !!m.session?.some((e) => e.fait && e.pour.includes(id))

// un très vieux plan ne dit ni les parts, ni les mangeurs, ni le moment : un jour passé suffit
const dejaServi = (p: Plat, debut: number) => servicesDe(p).some((x) => creneau({ jour: x.r.jour, moment: x.r.moment ?? "soir" }) < debut)

// sa cuisine est passée : un plat du même jour a déjà été mangé, ou le jour de la session est fini pour une semaine planifiée avant de commencer
function jourPasse(m: Menu, p: Plat, debut: number) {
  const memeJour = (t: number) => dateDeCuisson(m, p).getTime() === t
  return (debut >= 0 && !m.en_route && memeJour(jourDeSession(m).getTime())) || m.plats.some((x) => memeJour(dateDeCuisson(m, x).getTime()) && dejaServi(x, debut))
}

// un foyer qui ne coche rien ce jour-là a cuisiné tout ce qui y était prévu, sauf un plat mis au plan après
const cuisineFaite = (m: Menu, p: Plat, debut: number) =>
  !p.ajoute && jourPasse(m, p, debut) && !m.plats.some((x) => commence(m, x.id) && dateDeCuisson(m, x).getTime() === dateDeCuisson(m, p).getTime())

// debut : le créneau du prochain repas, négatif avant le jour 1 du plan
export const dejaCuit = (m: Menu, p: Plat, debut: number) => commence(m, p.id) || dejaServi(p, debut) || cuisineFaite(m, p, debut)

// Le jour où un plat a vraiment été cuisiné : une étape cochée avant le jour prévu dit qu'il l'a été plus tôt ; cochée plus d'une semaine avant, c'était pour voir
function cuisineLe(m: Menu, p: Plat): number {
  const coches = (m.session ?? []).flatMap((e) => (e.fait && e.le && e.pour.includes(p.id) ? [Date.parse(jourParis(new Date(e.le)))] : []))
  const prevu = dateDeCuisson(m, p).getTime()
  return Math.min(prevu, ...coches.filter((t) => t >= prevu - 7 * DAY))
}
const jourDans = (m: Pick<Menu, "semaine" | "depart">, t: number) => Math.round((t - dateDuJourDuPlan(m, 1).getTime()) / DAY) + 1

// les plats dont une étape a été cochée avant le jour prévu comptent leur garde depuis ce jour-là
export const cuitsEnAvance = (m: Menu): Menu => ({ ...m, plats: m.plats.map((p) => (cuisineLe(m, p) < dateDeCuisson(m, p).getTime() ? { ...p, cuit: jourDans(m, cuisineLe(m, p)) } : p)) })

// Pour chaque plat déjà cuisiné, son jour dans un plan qui commence le jour depart ; debut : le prochain repas de ce plan-là
export function joursCuits(avant: Menu | null, depart: number, debut: number): Map<string, number> {
  if (!avant) return new Map()
  const apres = { semaine: avant.semaine, depart }
  // le même repas, compté dans l'ancien plan
  const ici = debut + (jourDans(avant, dateDuJourDuPlan(apres, 1).getTime()) - 1) * 2
  return new Map(avant.plats.filter((p) => dejaCuit(avant, p, ici)).map((p) => [p.id, jourDans(apres, cuisineLe(avant, p))]))
}

// le nouveau plan, où les plats déjà cuisinés gardent leur jour ; les autres se cuisinent au jour du nouveau plan
export function dejaCuits(avant: Menu | null, apres: Menu, debut: number): Menu {
  const cuits = joursCuits(avant, apres.depart ?? 1, debut)
  const ajoutes = new Set(avant?.plats.filter((p) => p.ajoute).map((p) => p.id))
  return {
    ...apres,
    plats: apres.plats.map((p) => ({
      ...p,
      ...(ajoutes.has(p.id) ? { ajoute: true as const } : {}),
      // un soir choisi depuis passe devant
      ...(cuits.has(p.id) && !p.jour_cuisson ? { cuit: cuits.get(p.id) } : {}),
    })),
  }
}

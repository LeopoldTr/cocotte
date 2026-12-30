import { DAY } from "./commun.ts"
import { dateDeCuisson, dateDuJourDuPlan } from "./jour-de-cuisson.ts"
import { passesDe } from "./passe.ts"
import type { Menu, Plat } from "./types.ts"

// Les plats d'un plan validé qui sont déjà cuisinés : refaire le plan ne les rajeunit pas.

export const commence = (m: Menu, id: string) => !!m.session?.some((e) => e.fait && e.pour.includes(id))

// un foyer qui ne coche rien : un plat cuisiné le même jour a déjà été mangé, la cuisine de ce jour-là est donc faite
function cuisineFaite(m: Menu, p: Plat, debut: number) {
  const jour = dateDeCuisson(m, p).getTime()
  const ensemble = m.plats.filter((x) => dateDeCuisson(m, x).getTime() === jour)
  return !ensemble.some((x) => commence(m, x.id)) && ensemble.some((x) => passesDe(x, debut).length > 0)
}

// déjà servi, ou une étape cochée, ou cuisiné avec un plat déjà mangé ; debut : le créneau du prochain repas
export const dejaCuit = (m: Menu, p: Plat, debut: number) => commence(m, p.id) || passesDe(p, debut).length > 0 || cuisineFaite(m, p, debut)

// le nouveau plan, où les plats déjà cuisinés gardent leur jour ; les autres se cuisinent au jour du nouveau plan
export function dejaCuits(avant: Menu | null, apres: Menu, debut: number): Menu {
  const jour = (p: Plat) => Math.round((dateDeCuisson(avant as Menu, p).getTime() - dateDuJourDuPlan(apres, 1).getTime()) / DAY) + 1
  const cuits = new Map((avant?.plats ?? []).filter((p) => dejaCuit(avant as Menu, p, debut)).map((p) => [p.id, p]))
  return {
    ...apres,
    plats: apres.plats.map((p) => {
      const ancien = cuits.get(p.id)
      // un soir choisi depuis passe devant
      return ancien && !p.jour_cuisson ? { ...p, cuit: jour(ancien) } : p
    }),
  }
}

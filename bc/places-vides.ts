import { partsDe } from "./combler.ts"
import { EPS } from "./commun.ts"
import { ageAuJour, avantCuisson, garde } from "./conservation.ts"
import { creneau, est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { reunir } from "./reserver.ts"
import { quand, servicesDe, somme } from "./passe.ts"
import type { Service } from "./passe.ts"
import type { Catalog, Mangeur, Menu, Plat } from "./types.ts"

// Le planificateur compte un plat ajouté en cours de semaine comme cuisiné à la session : s'il se garde peu, il ne le sert nulle part.
// Les places restées vides reçoivent ces portions, selon le vrai jour de cuisine ; aucun repas déjà servi ne bouge.

export type Places = { personnes: Pick<Mangeur, "id" | "part">[]; debut: number; peut: (plat: string, mangeurs: string[]) => boolean; catalogue: Catalog }

const enTrop = (p: Plat) => p.portions - somme(servicesDe(p))
const aTemps = (m: Menu, p: Plat, r: Repas, cat: Catalog) => !avantCuisson(p, r.jour, r.moment) && (p.congelable || ageAuJour(p, r.jour, m) <= garde(p, cat))

// ceux qui n'ont pas de plat à ce repas et que ce plat peut nourrir, tant qu'il en reste
function nourris(p: Plat, ids: string[], o: Places): string[] {
  let reste = enTrop(p)
  return ids.filter((id) => {
    const part = partsDe([id], o.personnes)
    if (part > reste + EPS || !o.peut(p.id, [id])) return false
    reste -= part
    return true
  })
}

// le même plat au même repas ne fait qu'un service
const servir = (p: Plat, r: Repas, ids: string[], o: Places): Plat => {
  const neuf: Service = { r, plat: p.id, parts: partsDe(ids, o.personnes), mangeurs: ids }
  return { ...p, ...quand(reunir([...servicesDe(p), neuf])) }
}

// le plat qui nourrit le plus de monde ; à égalité un autre que celui de l'autre repas du jour, puis celui qui se garde le moins
function meilleur(m: Menu, r: Repas, ids: string[], o: Places) {
  const memeJour = (p: Plat) => servicesDe(p).some((x) => x.r.jour === r.jour && x.r.moment !== r.moment)
  return m.plats
    .filter((p) => enTrop(p) > EPS && aTemps(m, p, r, o.catalogue))
    .map((p) => ({ p, qui: nourris(p, ids, o) }))
    .filter((x) => x.qui.length)
    .sort((a, b) => b.qui.length - a.qui.length || Number(memeJour(a.p)) - Number(memeJour(b.p)) || garde(a.p, o.catalogue) - garde(b.p, o.catalogue))[0]
}

function remplir(m: Menu, r: Repas, o: Places): Menu {
  const ids = m.non_couverts?.find((n) => est(r, n))?.mangeurs ?? []
  const x = meilleur(m, r, ids, o)
  if (!x) return m
  const non_couverts = m.non_couverts?.map((n) => (est(r, n) ? { ...n, mangeurs: ids.filter((id) => !x.qui.includes(id)) } : n)).filter((n) => n.mangeurs.length)
  return remplir({ ...m, plats: m.plats.map((p) => (p === x.p ? servir(p, r, x.qui, o) : p)), non_couverts }, r, o)
}

export function remplirPlaces(m: Menu, o: Places): Menu {
  // un repas vidé à la main (échangé avec un repas vide) le reste
  const libres = (m.non_couverts ?? []).filter((n) => creneau(n) >= o.debut && !m.echanges?.some((r) => est(r, n)))
  return libres.sort((a, b) => creneau(a) - creneau(b)).reduce((menu, { jour, moment }) => remplir(menu, { jour, moment }, o), m)
}

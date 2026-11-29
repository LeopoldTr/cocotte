import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { lookup } from "./catalogue.ts"
import { DAY, EPS } from "./commun.ts"
import { animal } from "./regimes.ts"
import type { Catalog, Line, Menu, Plat } from "./types.ts"

// Portions servies au k-ième service d'un plat ; un ancien menu les répartit également
export const partDe = (p: Plat, k: number) => p.parts?.[k] ?? p.portions / p.jours.length

// Jours au frigo d'un plat cuisiné maison : 3 au plus (ANSES), 2 avec du poisson
export function garde(p: { frigo_jours: number; ingredients: Line[] }, cat: Catalog): number {
  const poisson = p.ingredients.some((l) => {
    const found = lookup(cat, l.nom)
    return !!found && animal("poisson")(found[1])
  })
  return Math.min(p.frigo_jours, poisson ? 2 : 3)
}

// « dimanche 1er novembre »
const dateFr = (d: Date) => d.toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", timeZone: "UTC" }).replace(/ 1 /, " 1er ")

// Les boîtes de la session : date limite au frigo (session + garde), portions à congeler le jour même, et ce que dit l'étiquette
export function boites(m: Menu, cat: Catalog) {
  const dec = m.decalage ?? 0
  // la veille du jour 1 ; un ancien plan commence lundi, decalage jours après la session
  const session = new Date((m.depart ? debutDuPlan(m.semaine, m.depart).getTime() : mondayOf(m.semaine).getTime() - dec * DAY) - DAY)
  return {
    session: dateFr(session),
    plats: m.plats.map((p) => {
      const g = garde(p, cat)
      const congeler = p.jours.reduce((s, j, k) => s + (j + dec > g ? partDe(p, k) : 0), 0)
      const avant = dateFr(new Date(session.getTime() + g * DAY))
      return {
        plat: p.id,
        nom: p.nom,
        consommer_avant: avant,
        congeler,
        frigo: congeler < p.portions - EPS ? `à consommer avant le ${avant} au soir` : null,
        congelateur: congeler > EPS ? `congelé le ${dateFr(session)}, à sortir la veille du jour prévu` : null,
      }
    }),
  }
}

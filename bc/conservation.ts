import { lookup } from "./catalogue.ts"
import { DAY, EPS } from "./commun.ts"
import { dateDeCuisson, jourDeRattrapage, jourDeSession, jourDuPlat } from "./jour-de-cuisson.ts"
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

// Jours entre la cuisson d'un plat et son service au jour j : depuis son jour de cuisson, sinon depuis la session (veille du jour 1, decalage jours plus tôt)
// une semaine planifiée en cours de route cuisine le jour de son premier dîner servi, ou la veille de son premier déjeuner, pas à la session déjà passée (dateDeCuisson)
export function ageAuJour(p: Pick<Plat, "jour_cuisson" | "cuit">, j: number, m: Pick<Menu, "decalage" | "premier_repas"> = {}) {
  const jour = jourDuPlat(p)
  if (jour !== undefined) return j - jour
  const session = j + (m.decalage ?? 0)
  return Math.min(session, j - (jourDeRattrapage(m) ?? -Infinity))
}

// Servi avant d'être cuisiné : un jour avant le sien, ou le midi de ce jour (il est cuisiné pour le dîner)
export const avantCuisson = (p: Pick<Plat, "jour_cuisson">, j: number, moment?: string) => !!p.jour_cuisson && (j < p.jour_cuisson || (j === p.jour_cuisson && moment === "midi"))

// « dimanche 1er novembre »
const dateFr = (d: Date) => d.toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", timeZone: "UTC" }).replace(/ 1 /, " 1er ")

// un plat qui ne se congèle pas garde au frigo ses portions servies trop tard, une erreur le dit déjà
const congelables = (p: Plat, portions: number) => (p.congelable ? portions : 0)

// Les boîtes de chaque plat : date limite au frigo (cuisson + garde), portions à congeler le jour même, et ce que dit l'étiquette
export function boites(m: Menu, cat: Catalog) {
  const session = jourDeSession(m)
  return {
    session: dateFr(session),
    plats: m.plats.map((p) => {
      const g = garde(p, cat)
      const congeler = p.jours.reduce((s, j, k) => s + (ageAuJour(p, j, m) > g ? partDe(p, k) : 0), 0)
      const cuit = dateDeCuisson(m, p)
      const auFroid = congelables(p, congeler)
      const dernier = new Date(cuit.getTime() + g * DAY)
      const avant = dateFr(dernier)
      return {
        plat: p.id,
        nom: p.nom,
        consommer_avant: avant,
        congeler,
        // la même date, à lire par l'app : null quand tout le plat part au congélateur
        limite: auFroid < p.portions - EPS ? dernier.toISOString().slice(0, 10) : null,
        frigo: auFroid < p.portions - EPS ? `à consommer avant le ${avant} au soir` : null,
        congelateur: auFroid > EPS ? `congelé le ${dateFr(cuit)}, à sortir la veille du jour prévu` : null,
      }
    }),
  }
}

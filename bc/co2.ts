import { grams, lignesConnues } from "./catalogue.ts"
import type { Catalog, Menu, Plat, Reference } from "./types.ts"

// data/co2.json : kg CO2e par kg, par code CIQUAL
type Donnees = { catalog: Catalog; co2: Record<string, number> }

// L'empreinte carbone d'une portion, en kg CO2e (Agribalyse) ; les ingrédients sans valeur comptent 0 et sont listés.
export function dishCo2(m: Menu, p: Plat, d: Donnees): { kg: number; missing: string[] } {
  const lignes = lignesConnues(m, p, d.catalog).map((x) => ({ ...x, facteur: d.co2[x.it.co2_ciqual ?? x.it.ciqual ?? ""] }))
  const kg = lignes.reduce((s, x) => s + (grams(x.l, x.it) / 1000) * (x.facteur ?? 0), 0)
  return { kg: kg / p.portions, missing: lignes.filter((x) => x.facteur === undefined).map((x) => x.key) }
}

// La moyenne par portion servie de la semaine, chaque plat pesant ses portions.
export function menuCo2(m: Menu, d: Donnees): number {
  const portions = m.plats.reduce((s, p) => s + p.portions, 0)
  return portions ? m.plats.reduce((s, p) => s + dishCo2(m, p, d).kg * p.portions, 0) / portions : 0
}

// Rangée face aux repas types de l'ADEME : un repas végétarien en dessous de faible, un repas au bœuf au-dessus d'eleve.
export const niveauCo2 = (kg: number, s: Reference["co2"]) => (kg <= s.faible ? "faible" : kg <= s.eleve ? "moyen" : "eleve")

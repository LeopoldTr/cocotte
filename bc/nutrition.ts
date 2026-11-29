import { grams, lignesConnues } from "./catalogue.ts"
import type { Texte } from "./messages.ts"
import { nutrition as m } from "./messages/check.ts"
import { alerte } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"
import { NUTRIENTS } from "./types.ts"
import type { Data, Menu, Nutrition, Plat, Reference } from "./types.ts"

// Les repères d'une portion que le plat dépasse, en alertes [nutrition] (rapport de la semaine et fiche recette).
export function horsBornes(plat: string, sum: Nutrition, t: Reference["nutrition"]): Probleme[] {
  const bornes: [boolean, Texte][] = [
    [t.kcal_min <= sum.kcal && sum.kcal <= t.kcal_max, m.kcal(sum.kcal, t.kcal_min, t.kcal_max)],
    [sum.proteines >= t.proteines_min, m.proteines(sum.proteines, t.proteines_min)],
    [sum.lipides <= t.lipides_max, m.lipides(sum.lipides, t.lipides_max)],
    [sum.ags <= t.ags_max, m.ags(sum.ags, t.ags_max)],
    [sum.sel <= t.sel_max, m.sel(sum.sel, t.sel_max)],
    [sum.fibres >= t.fibres_min, m.fibres(sum.fibres, t.fibres_min)],
  ]
  return bornes.flatMap(([ok, quoi]) => (ok ? [] : [alerte("nutrition", m.parPortion(plat, quoi))]))
}

export function dishNutrition(m: Menu, p: Plat, d: Pick<Data, "catalog" | "ciqual">): { values: Nutrition; missing: string[] } {
  const values = Object.fromEntries(NUTRIENTS.map((n) => [n, 0])) as Nutrition
  const missing: string[] = []
  for (const { l, key, it } of lignesConnues(m, p, d.catalog)) {
    const food = it.ciqual ? d.ciqual[it.ciqual] : undefined
    if (!food) {
      missing.push(key)
      continue
    }
    // ponytail: valeur CIQUAL absente comptée 0 (liste blanche vérifiée par le test des données)
    for (const n of NUTRIENTS) values[n] += (grams(l, it) * (it.comestible ?? 1) * (food[n] ?? 0)) / 100
  }
  for (const n of NUTRIENTS) values[n] /= p.portions
  return { values, missing }
}

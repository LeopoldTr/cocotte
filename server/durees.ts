import { cuitsEnAvance } from "../bc/cuits.ts"
import { garde } from "../bc/conservation.ts"
import type { Catalog, Menu, Plat } from "../bc/types.ts"
import type { Db } from "./db.ts"
import type { Recette } from "./schemas.ts"

// Un plan validé garde ses recettes telles qu'elles étaient, sauf leur conservation, relue dans la recette d'aujourd'hui : modifiée depuis, elle peut tenir moins longtemps.
// Une étape cochée avant le jour prévu avance aussi la cuisson de son plat.
// Un plan d'avant les descriptions y prend aussi la sienne : elle peut nommer un allergène.
export async function dureesDuMoment(db: Db, catalogue: Catalog, foyer: string, semaine: string): Promise<(menu: Menu) => Menu> {
  const rows = await db.query<{ id: string; contenu: Recette }>(
    "select r.id, r.contenu from recettes r where r.id::text in (select p->>'id' from semaines s, jsonb_array_elements(s.menu->'plats') p where s.foyer_id = $1 and s.semaine = $2)",
    [foyer, semaine],
  )
  const recettes = new Map(rows.map((r) => [r.id, r.contenu]))
  const actuel = (p: Plat): Plat => {
    const r = recettes.get(p.id)
    return r ? { ...p, description: p.description ?? r.description, congelable: r.congelable, frigo_jours: garde(r, catalogue) } : p
  }
  return (menu) => cuitsEnAvance({ ...menu, plats: menu.plats.map(actuel) })
}

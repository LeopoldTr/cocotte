import { structurerEtape } from "../bc/etapes.ts"
import type { Db } from "./db.ts"

type Etape = { texte: string; attente?: number }
const tableau = (x: string) => `jsonb_array_elements(case when jsonb_typeof(${x}) = 'array' then ${x} else '[]' end)`

// Les recettes et les déroulés écrits avant la structure des étapes la reçoivent au démarrage, une fois : ensuite plus rien ne correspond.
export async function structurerExistantes(db: Db) {
  const recettes = await db.query<{ id: string; etapes: Etape[] }>(
    `select id, contenu->'etapes' as etapes from recettes where exists (select 1 from ${tableau("contenu->'etapes'")} e where not (e ? 'gestes'))`,
  )
  for (const r of recettes) await db.query("update recettes set contenu = jsonb_set(contenu, '{etapes}', $1::text::jsonb) where id = $2", [JSON.stringify(r.etapes.map(structurerEtape)), r.id])
  const semaines = await db.query<{ id: string; session: Etape[] }>(
    `select id, menu->'session' as session from semaines where exists (select 1 from ${tableau("menu->'session'")} e where not (e ? 'gestes'))`,
  )
  for (const s of semaines) await db.query("update semaines set menu = jsonb_set(menu, '{session}', $1::text::jsonb) where id = $2", [JSON.stringify(s.session.map(structurerEtape)), s.id])
  return { recettes: recettes.length, semaines: semaines.length }
}

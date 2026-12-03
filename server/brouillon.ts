import { norm } from "../bc/commun.ts"
import type { Db } from "./db.ts"

// Le brouillon d'une semaine : les recettes vérifiées par l'assistant, une par nom, la dernière version gagne ; un nouveau brief le vide
type Nommee = { nom: string }

// le brouillon est celui de l'assistant d'un membre : deux membres qui rédigent en même temps ne se marchent pas dessus
export const lireBrouillon = async <R extends Nommee>(db: Db, membreId: string, semaine: string): Promise<R[]> =>
  (await db.query<{ recettes: R[] }>("select recettes from brouillons where membre_id = $1 and semaine = $2", [membreId, semaine]))[0]?.recettes ?? []

export const ecrireBrouillon = (db: Db, membreId: string, semaine: string, recettes: Nommee[]) =>
  db.query("insert into brouillons (membre_id, semaine, recettes) values ($1, $2, $3::text::jsonb) on conflict (membre_id, semaine) do update set recettes = excluded.recettes", [
    membreId,
    semaine,
    JSON.stringify(recettes),
  ])

// une recette renvoyée sous le même nom remplace l'ancienne à sa place, une nouvelle s'ajoute à la fin ; un doublon d'un même envoi ne compte pas
export function fusionner<R extends Nommee>(brouillon: R[], recettes: R[], retirer: string[] = []): R[] {
  const out = brouillon.filter((b) => !retirer.some((n) => norm(n) === norm(b.nom)))
  for (const r of recettes.filter((x, i) => recettes.findIndex((y) => norm(y.nom) === norm(x.nom)) === i)) {
    const i = out.findIndex((b) => norm(b.nom) === norm(r.nom))
    if (i >= 0) out[i] = r
    else out.push(r)
  }
  return out
}

// celles du brouillon qui portent ces noms, toutes sans noms
export const parNoms = <R extends Nommee>(brouillon: R[], noms?: string[]) => (noms ? brouillon.filter((x) => noms.some((n) => norm(n) === norm(x.nom))) : brouillon)

export const nomsAbsents = (brouillon: Nommee[], noms: string[]) => noms.filter((n) => !brouillon.some((b) => norm(b.nom) === norm(n)))

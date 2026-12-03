import { norm } from "../bc/commun.ts"
import type { Db } from "./db.ts"

// Le brouillon d'une semaine : les recettes vérifiées par l'assistant, une par nom, la dernière version gagne
type Nommee = { nom: string }

export const lireBrouillon = async <R extends Nommee>(db: Db, foyerId: string, semaine: string): Promise<R[]> =>
  (await db.query<{ brouillon: R[] }>("select brouillon from semaines where foyer_id = $1 and semaine = $2", [foyerId, semaine]))[0]?.brouillon ?? []

export const ecrireBrouillon = (db: Db, foyerId: string, semaine: string, recettes: Nommee[]) =>
  db.query("update semaines set brouillon = $3::text::jsonb where foyer_id = $1 and semaine = $2", [foyerId, semaine, JSON.stringify(recettes)])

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

export const nomsAbsents = (brouillon: Nommee[], noms: string[]) => noms.filter((n) => !brouillon.some((b) => norm(b.nom) === norm(n)))

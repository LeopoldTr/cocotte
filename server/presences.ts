import { sejours as msg } from "../bc/messages/sejours.ts"
import { HttpError } from "./http.ts"
import type { Db } from "./db.ts"
import type { Sejour } from "../bc/sejours.ts"
import type { Allergene, Moment } from "../bc/types.ts"

// Les colonnes d'un séjour, lues en texte : une date n'a pas de fuseau
// (la base les veut toutes les quatre, ou aucune)
export type LigneSejour = { annule: boolean } & ({ debut: string; debut_moment: Moment; fin: string; fin_moment: Moment } | { debut: null })
export const COLONNES_SEJOUR = "f.debut::text as debut, f.debut_moment, f.fin::text as fin, f.fin_moment, f.annule_le is not null as annule"

export type SejourLu = Sejour & { annule: boolean }
// null : une maison
export const lireSejour = (id: string, l: LigneSejour): SejourLu | null =>
  l.debut === null ? null : { id, debut: { jour: l.debut, moment: l.debut_moment }, fin: { jour: l.fin, moment: l.fin_moment }, annule: l.annule }

// Deux fiches d'une même personne : reliées par un compte, ou par la fiche de la maison que suivent les séjours
const MEME_PERSONNE = "(b.compte = a.compte or coalesce(b.suit, b.id) = coalesce(a.suit, a.id))"

// Les séjours, hors de ce foyer, où chacune de ses fiches compte ; un séjour annulé ne retient plus personne
export async function sejoursAilleurs(db: Db, foyerId: string): Promise<Map<string, Sejour[]>> {
  const rows = await db.query<LigneSejour & { fiche: string; id: string }>(
    `select a.id as fiche, f.id, ${COLONNES_SEJOUR} from membres a join membres b on b.foyer_id <> a.foyer_id and ${MEME_PERSONNE}
     join foyers f on f.id = b.foyer_id where a.foyer_id = $1 and f.debut is not null and f.annule_le is null`,
    [foyerId],
  )
  const par = new Map<string, Sejour[]>()
  for (const r of rows) {
    const s = lireSejour(r.id, r)
    if (s) par.set(r.fiche, [...(par.get(r.fiche) ?? []), s])
  }
  return par
}

// Une allergie qui vient de la maison ne se retire pas depuis le séjour : son code ne doit rien pouvoir y effacer
export async function garderAllergies(db: Db, id: string, { profil }: { profil?: { allergenes?: Allergene[] } }) {
  const voulues = profil?.allergenes
  if (!voulues) return
  const [x] = await db.query<{ nom: string; allergenes: Allergene[] }>(
    `select c.nom, array_to_json(array(select a from jsonb_array_elements_text(h.profil->'allergenes') a where a <> all($2::text[]))) as allergenes
     from membres c join membres h on h.id = c.suit where c.id = $1`,
    [id, voulues],
  )
  if (x?.allergenes.length) throw new HttpError(409, [msg.allergieDeLaMaison(x.nom, x.allergenes)])
}

// Rien ne se propose, ne se rédige ni ne se planifie pour une semaine où personne n'est là
export const exigerQuelquun = (ctx: { personne: boolean }) => {
  if (ctx.personne) throw new HttpError(409, [msg.personneIci()])
}

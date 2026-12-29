import { createHash } from "node:crypto"
import { readFileSync } from "node:fs"
import type { Hono } from "hono"
import { z } from "zod"
import { affinite, gout, type Signal } from "../bc/gouts.ts"
import type { Langue } from "../bc/messages.ts"
import { ENVIES_EN } from "../bc/messages/referentiel.ts"
import type { Db } from "./db.ts"
import type { Env } from "./http.ts"
import { NON_COPIEE, VISIBLE } from "./visibles.ts"

// [id, libellé montré au foyer, ce que l'envie veut dire, critères vrai/faux facultatifs]
type Tag = [string, string, string, { true: string; false: string }?]

const RAW = readFileSync(new URL("../data/envies.json", import.meta.url), "utf8")
const TAGS: Tag[] = JSON.parse(RAW).tags
// changer le vocabulaire invalide les envies déjà enregistrées : elles ne comptent plus tant qu'on ne les redonne pas
export const VERSION = createHash("sha256").update(RAW).digest("hex").slice(0, 12)
export const vocabulaire = TAGS.map(([id, libelle]) => ({ id, libelle }))
// ce que l'assistant lit pour étiqueter une recette
export const consignesEnvies = TAGS.map(([id, libelle, consigne]) => `${id} (${libelle}) : ${consigne}`)

// Les envies auxquelles répond une recette, données par l'assistant qui l'a rédigée : 1 pour celles qu'il retient, 0 pour les autres (la note maximale que Jev donnait).
export function etiqueter(db: Db, recetteId: string, ids: string[]) {
  const scores = Object.fromEntries(vocabulaire.map(({ id }) => [id, ids.includes(id) ? 1 : 0]))
  return db.query(
    "insert into envies (recette_id, version, scores) values ($1, $2, $3::text::jsonb) on conflict (recette_id) do update set version = excluded.version, scores = excluded.scores, note_le = now()",
    [recetteId, VERSION, JSON.stringify(scores)],
  )
}

// Rang de chaque recette parmi celles du foyer, tag par tag (0 = la moins, 1 = la plus, ex aequo au milieu) :
// un tag subjectif n'a pas de valeur absolue, seul l'ordre des recettes compte.
const rangs = (notes: Record<string, Record<string, number>>) => {
  const ids = Object.keys(notes)
  const out: Record<string, Record<string, number>> = Object.fromEntries(ids.map((id) => [id, {}]))
  for (const { id: tag } of vocabulaire) {
    const tries = ids.map((id) => notes[id][tag]).filter((v) => v !== undefined).sort((a, b) => a - b)
    const absents = ids.length - tries.length
    for (const id of ids) out[id][tag] = rang(tries, absents, notes[id][tag], ids.length)
  }
  return out
}

// nombre de valeurs triées en tête qui vérifient avant (recherche binaire)
const compter = (tries: number[], avant: (x: number) => boolean) => {
  let [lo, hi] = [0, tries.length]
  while (lo < hi) {
    const mid = (lo + hi) >> 1
    if (avant(tries[mid])) lo = mid + 1
    else hi = mid
  }
  return lo
}

// une note absente n'est sous aucune autre et n'égale que les absentes, comme les comparaisons d'undefined
const rang = (tries: number[], absents: number, v: number | undefined, n: number) => {
  if (n <= 1) return 0.5
  const dessous = v === undefined ? 0 : compter(tries, (x) => x < v)
  const egaux = (v === undefined ? absents : compter(tries, (x) => x <= v) - dessous) - 1
  return Math.round(((dessous + egaux / 2) / (n - 1)) * 1000) / 1000
}

// les recettes que voit le foyer (les siennes et le catalogue) classées par envie, à jour avec le vocabulaire ; une recette sans envies est absente
export async function rangsDuFoyer(db: Db, foyerId: string) {
  const rows = await db.query<{ id: string; scores: Record<string, number> }>(
    `select e.recette_id as id, e.scores from envies e join recettes r on r.id = e.recette_id where ${VISIBLE} and ${NON_COPIEE} and e.version = $2`,
    [foyerId, VERSION],
  )
  return rangs(Object.fromEntries(rows.map((r) => [r.id, r.scores])))
}

// Le goût appris du foyer (bc/gouts.ts) : ses cœurs et ses top contre ses passes et ses bof, sur les rangs de ce qu'il voit
export async function goutDuFoyer(db: Db, foyerId: string) {
  const [r, signaux] = await Promise.all([
    rangsDuFoyer(db, foyerId),
    db.query<Signal>(
      `select a.recette_id as id, case a.avis when 'aime' then 1 else -1 end as poids from avis a join membres mb on mb.id = a.membre_id where mb.foyer_id = $1
       union all
       select n.recette_id, case n.note when 'top' then 1 else -1 end from notes n join membres mb on mb.id = n.membre_id where mb.foyer_id = $1 and n.note <> 'bien'`,
      [foyerId],
    ),
  ])
  const g = gout(signaux, r)
  return { rangs: r, gout: g, affinite: (id: string) => affinite(g, r[id]) }
}

// Les envies qu'on propose d'un toucher pour composer la semaine, dans l'ordre de la saison ; enfants et boîte (les moins fiables) et croustillant n'en sont pas
const PUCES = {
  ete: ["estival", "frais_leger", "depaysant", "parfume", "gourmand", "festif"],
  hiver: ["reconfortant", "gourmand", "classique", "depaysant", "parfume", "festif"],
  entre: ["reconfortant", "frais_leger", "depaysant", "classique", "parfume", "festif"],
}
const SAISON_DU_MOIS = ["hiver", "hiver", "entre", "entre", "entre", "ete", "ete", "ete", "entre", "entre", "hiver", "hiver"] as const
// mois de saison du foyer (hémisphère sud décalé) ; null sous les tropiques, sans saisons marquées
export const pucesDuMois = (mois: number | null, langue: Langue) =>
  PUCES[mois === null ? "entre" : SAISON_DU_MOIS[mois - 1]].map((id) => ({ id, libelle: (langue === "en" ? ENVIES_EN[id] : vocabulaire.find((v) => v.id === id)?.libelle) ?? id }))
export const Envie = z.enum(vocabulaire.map((v) => v.id) as [string, ...string[]])

export function routesEnvies(app: Hono<Env>, db: Db) {
  app.get("/envies", async (c) => c.json({ vocabulaire, recettes: await rangsDuFoyer(db, c.get("membre").foyer_id) }))
}

import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { isoWeek, mondayOf } from "../bc/calendrier.ts"
import { lookup } from "../bc/catalogue.ts"
import { check } from "../bc/check.ts"
import { msgCheck as msg } from "../bc/messages/check.ts"
import { structurerEtape } from "../bc/etapes.ts"
import { ordonner } from "../bc/gouts.ts"
import { erreur } from "../bc/problemes.ts"
import { etiquettes } from "../bc/regimes.ts"
import { moisSaison } from "../bc/saisons.ts"
import { distance, structure } from "../bc/structure.ts"
import type { Menu } from "../bc/types.ts"
import type { AppData } from "./contexte.ts"
import type { Db } from "./db.ts"
import { goutDuFoyer } from "./envies.ts"
import { HttpError, parse } from "./http.ts"
import type { Env } from "./http.ts"
import type { Semaines } from "./semaines.ts"
import type { Equipement } from "../bc/referentiel.ts"
import type { Recette } from "./schemas.ts"

// Le catalogue partagé : des recettes sans foyer, servies une fois vérifiées, que chaque membre découvre en cartes.

// Une recette du catalogue doit passer check sans erreur bloquante (celles qui empêchent de valider une semaine), servie seule ; portions et nutrition restent des alertes.
function controlerRecette(data: AppData, r: Recette) {
  const plat = { id: "r", nom: r.nom, cuisine: r.cuisine, portions: r.portions, jours: [1], repas: ["soir" as const], frigo_jours: r.frigo_jours, congelable: r.congelable, ingredients: r.ingredients, etapes: r.etapes }
  const menu: Menu = { semaine: "2000-W01", params: { portions: r.portions, plats: 1, budget: 1000 }, plats: [plat] }
  const foyer = { budget_max: 1000, session_max_min: 600, anti_repetition_semaines: 0, exclus: [], a_eviter: [], cuisines: [r.cuisine] }
  const res = check(menu, { ...data, foyer, history: [] })
  return { erreurs: res.errors.filter((e) => e.bloquante), alertes: [...res.errors.filter((e) => !e.bloquante), ...res.warnings] }
}

const cle = (data: AppData, nom: string) => lookup(data.catalog, nom)?.[0] ?? nom
const STATUT = ["verifiee", "brouillon"] as const

// Sous ce seuil de distance structurelle (bc/structure.ts), deux recettes sont le même plat, quel que soit leur titre
const SEUIL_DOUBLON = 0.4
const REGIMES = { omnivore: null, "sans porc": "sans_porc", végétarien: "vegetarien", vegan: "vegetalien" } as const
export type RegimeCase = keyof typeof REGIMES

export type Meta = { saisons: number[]; equipement: Equipement[]; cle: string | null; regime?: RegimeCase; concept?: object }

// La plus proche recette du catalogue, sur la structure
async function plusProche(db: Db, data: AppData, r: Recette) {
  const rows = await db.query<{ contenu: Recette }>("select r.contenu from recettes r join catalogue_meta cm on cm.recette_id = r.id where r.foyer_id is null and cm.statut <> 'retiree'")
  const s = structure(r, data.catalog)
  return rows.map((x) => ({ nom: x.contenu.nom, d: distance(s, structure(x.contenu, data.catalog)) })).sort((a, b) => a.d - b.d)[0]
}

const horsRegime = (data: AppData, r: Recette, regime: RegimeCase) => {
  const exige = REGIMES[regime]
  return exige && !etiquettes(r, data.catalog)[exige] ? [erreur("regime", msg.horsRegime(regime))] : []
}
const doublon = (proche?: { nom: string; d: number }) => (proche && proche.d < SEUIL_DOUBLON ? [erreur("doublon", msg.memePlat(proche.nom, proche.d))] : [])

// Ce qu'une case du plan de constitution demande en plus de check : le régime annoncé, et un plat qui n'est pas déjà au catalogue
const controlerCase = async (db: Db, data: AppData, r: Recette, meta: Meta) =>
  meta.cle ? [...horsRegime(data, r, meta.regime ?? "omnivore"), ...doublon(await plusProche(db, data, r))] : []

// Idempotent par case et par nom : une recette déjà au catalogue n'est ni recréée ni recontrôlée. Propre, du régime de sa case et pas en double → verifiee, sinon brouillon.
export async function ajouterAuCatalogue(db: Db, data: AppData, brute: Recette, meta: Meta) {
  // les noms ramenés aux clés du catalogue d'ingrédients ; un inconnu reste tel quel et check le refuse
  const contenu = { ...brute, ingredients: brute.ingredients.map((l) => ({ ...l, nom: cle(data, l.nom) })), etapes: brute.etapes.map(structurerEtape) }
  const [deja] = await db.query<{ id: string; statut: string }>(
    "select r.id, cm.statut from recettes r join catalogue_meta cm on cm.recette_id = r.id where r.foyer_id is null and (r.contenu->>'nom' = $1 or cm.cle = $2)",
    [contenu.nom, meta.cle],
  )
  if (deja) return { ...deja, nouvelle: false }
  const base = controlerRecette(data, contenu)
  const controle = { ...base, erreurs: [...base.erreurs, ...(await controlerCase(db, data, contenu, meta))] }
  const statut = STATUT[Math.min(1, controle.erreurs.length)]
  const [{ id }] = await db.query<{ id: string }>("insert into recettes (foyer_id, contenu) values (null, $1::text::jsonb) returning id", [JSON.stringify(contenu)])
  await db.query("insert into catalogue_meta (recette_id, statut, saisons, equipement, controle, cle, concept) values ($1, $2, $3, $4, $5::text::jsonb, $6, $7::text::jsonb)", [
    id,
    statut,
    meta.saisons,
    meta.equipement,
    JSON.stringify(controle),
    meta.cle,
    meta.concept ? JSON.stringify(meta.concept) : null,
  ])
  return { id, statut, nouvelle: true }
}

// sans équipement déclaré, le foyer a des plaques et un four (comme dans le prompt de génération)
export const equipementDuFoyer = (e: Equipement[]): Equipement[] => (e.length ? e : ["four"])

export function routesPartage(app: Hono<Env>, s: Semaines) {
  const { db, now, foyerOf, mangeurs, mangeable, visibleRecipe, recettesVues } = s

  // le ❤ de la fiche et les cartes de Découvrir, valables hors de toute semaine
  app.put("/recettes/:id/avis", async (c) => {
    const m = c.get("membre")
    const row = await visibleRecipe(m, c.req.param("id"))
    const { avis } = await parse(c.req, z.object({ avis: z.enum(["aime", "passe"]) }))
    await db.query(
      "insert into avis (recette_id, membre_id, avis) values ($1, $2, $3) on conflict (recette_id, membre_id) do update set avis = excluded.avis, cree_le = now()",
      [row.id, m.id, avis],
    )
    return c.json({ avis })
  })

  app.delete("/recettes/:id/avis", async (c) => {
    const m = c.get("membre")
    const row = await visibleRecipe(m, c.req.param("id"))
    await db.query("delete from avis where recette_id = $1 and membre_id = $2", [row.id, m.id])
    return c.body(null, 204)
  })

  // Les prochaines cartes de ce membre : catalogue vérifié pas encore vu par lui, que le foyer peut manger et cuisiner ;
  // celles qu'un autre a aimées (« à convaincre ») d'abord, puis la saison, puis un ordre propre à chacun.
  app.get("/decouvrir", async (c) => {
    const m = c.get("membre")
    const n = z.coerce.number().int().min(1).max(30).default(10).safeParse(c.req.query("n"))
    if (!n.success) throw new HttpError(400, [http.nEntre()])
    // les habitués, même en voyage cette semaine : on découvre pour les prochaines
    const [foyer, convives] = await Promise.all([foyerOf(m), mangeurs(m.foyer_id)])
    const equipement = equipementDuFoyer(foyer.reglages.equipement)
    const mois = moisSaison(mondayOf(isoWeek(now())).getUTCMonth() + 1, foyer.reglages.pays)
    const rows = await db.query<{ id: string; contenu: Recette; convaincre: boolean; saison: boolean }>(
      `select r.id, r.contenu,
         exists (select 1 from avis a join membres mb on mb.id = a.membre_id where a.recette_id = r.id and mb.foyer_id = $2 and a.avis = 'aime')
           and not exists (select 1 from avis a join membres mb on mb.id = a.membre_id where a.recette_id = r.id and mb.foyer_id = $2 and a.avis = 'passe') as convaincre,
         (cardinality(cm.saisons) = 0 or $4::int is null or $4 = any(cm.saisons)) as saison
       from recettes r join catalogue_meta cm on cm.recette_id = r.id
       where r.foyer_id is null and cm.statut = 'verifiee' and cm.equipement <@ $3::text[]
         and not exists (select 1 from avis a where a.recette_id = r.id and a.membre_id = $1)
         and not exists (select 1 from recettes c where c.origine_id = r.id and c.foyer_id = $2)
       order by convaincre desc, saison desc, md5(r.id::text || $1::text)`,
      [m.id, m.foyer_id, equipement, mois],
    )
    // les goûts appris du foyer retrient chaque groupe (à convaincre, de saison), une carte sur cinq reste au hasard
    const { affinite } = await goutDuFoyer(db, m.foyer_id)
    const groupe = (r: (typeof rows)[number]) => 2 * Number(!r.convaincre) + Number(!r.saison)
    const ids = ordonner(rows.filter((r) => mangeable(r.contenu, convives)), groupe, (r) => affinite(r.id))
      .slice(0, n.data)
      .map((r) => r.id)
    const vues = new Map((await recettesVues(m, ids, c.get("langue"))).map((r) => [r.id, r]))
    return c.json(ids.flatMap((id) => vues.get(id) ?? []))
  })
}

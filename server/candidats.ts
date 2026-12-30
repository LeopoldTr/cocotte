import { etapesIncoherentes } from "../bc/autonomie.ts"
import type { Langue } from "../bc/messages.ts"
import { http } from "../bc/messages/http.ts"
import { classer } from "../bc/proposition.ts"
import type { Candidat } from "../bc/proposition.ts"
import { aEviterT } from "../bc/regimes.ts"
import type { ContexteSemaine as Contexte } from "./contexte.ts"
import { goutDuFoyer } from "./envies.ts"
import { HttpError } from "./http.ts"
import type { Membre } from "./http.ts"
import { equipementDuFoyer } from "./partage.ts"
import type { Recette } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

type Semaine = Awaited<ReturnType<Semaines["weekView"]>>
type Vue = Awaited<ReturnType<Semaines["recettesVues"]>>[number]
export type Cand = Vue & Candidat

// la recette telle que le plan la sert, sans ce que la bibliothèque y ajoute
export const contenu = (v: Vue): Recette => ({
  nom: v.nom,
  description: v.description,
  cuisine: v.cuisine,
  portions: v.portions,
  ingredients: v.ingredients,
  etapes: v.etapes,
  frigo_jours: v.frigo_jours,
  congelable: v.congelable,
  froid: v.froid,
  jour_j: v.jour_j,
  rangement: v.rangement,
})

// les recettes que la semaine peut servir, des préférées aux autres : mangeables par le foyer, cuisinables avec son équipement, ni mangées récemment ni écartées cette semaine
export const candidatsDe = ({ db, data, mangeable, recettesVues, menusRecents }: Semaines) => async (m: Membre, ctx: Contexte, week: Semaine, envie?: string, langue: Langue = "fr") => {
  const equipement = equipementDuFoyer(ctx.foyer.reglages.equipement)
  const besoins = new Map(
    (await db.query<{ recette_id: string; equipement: string[] }>("select recette_id, equipement from catalogue_meta")).map((x) => [x.recette_id, x.equipement]),
  )
  const recentes = new Set((await menusRecents(m.foyer_id, week.semaine, ctx.foyer.reglages.anti_repetition_semaines)).flatMap((w) => w.plats.map((p) => p.id)))
  const ecartees = new Set(week.ecartees.map((e) => e.nom))
  // une recette dont les étapes servent aussi d'autres plats (ancien déroulé commun) fausserait courses et cuisine
  const cuisinable = (r: Vue) => (besoins.get(r.id) ?? []).every((e) => (equipement as string[]).includes(e)) && etapesIncoherentes(r, data.catalog).length === 0
  // sans catalogue (pas encore chargé), la semaine ne piocherait que dans les vieilles recettes du foyer
  if (!(await db.query("select 1 from recettes where foyer_id is null limit 1")).length) throw new HttpError(503, [http.catalogueNonCharge()])
  const toutes = await recettesVues(m, null, langue)
  const vues = toutes.filter((r) => mangeable(r, ctx.convives) && cuisinable(r) && !recentes.has(r.id) && !ecartees.has(r.nom))
  const { rangs, affinite } = await goutDuFoyer(db, m.foyer_id)
  return classer(
    vues.map((r) => ({
      ...r,
      top: r.notes.some((n) => n.note === "top"),
      bof: r.notes.some((n) => n.note === "bof"),
      passee: r.avis.some((a) => a.avis === "passe"),
      evitee: aEviterT(r, ctx.convives, data.catalog).length > 0,
    })),
    envie ? (id) => rangs[id]?.[envie] : undefined,
    affinite,
  )
}

import type { Context, Hono } from "hono"
import { jourDeLaSemaine } from "../bc/calendrier.ts"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import type { Choix } from "../bc/planning.ts"
import { remplacerPlatT } from "../bc/remplacement.ts"
import { nouvellesBloquantes } from "../bc/semaine.ts"
import type { Menu } from "../bc/types.ts"
import { HttpError, parse } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { empreinteDe } from "./plan.ts"
import type { Semaines } from "./semaines.ts"

type Suivie = { id: string; portions: number; jour: number | null }

// Changer un plat du plan validé pas encore commencé, sans revalider : les autres plats, la session et ses coches restent
export function routesPlatsPlan(app: Hono<Env>, s: Semaines) {
  const { db, weekParam, weekView, weekResponse, selection, verify, visibleRecipe } = s
  // une recette supprimée depuis la validation n'a plus de proposition à suivre
  // la remplaçante prend aussi le jour de cuisson du plat
  const UPSERT =
    "insert into propositions (semaine_id, recette_id, auteur_id, portions, jour_cuisson) select $1, $2, $3, $4, $5 where exists (select 1 from recettes where id = $2) on conflict (semaine_id, recette_id) do update set portions = excluded.portions, jour_cuisson = excluded.jour_cuisson"

  // le menu tel qu'en base, sans les marques de lecture : comparé à l'écriture, une coche de l'autre téléphone entre-temps fait recommencer
  const enBase = async (semaineId: string) => {
    const [{ menu }] = await db.query<{ menu: Menu | null }>("select menu from semaines where id = $1", [semaineId])
    if (!menu) throw new HttpError(409, [http.aucunPlan()])
    return menu
  }

  // la recette qui prend les repas et les portions du plat
  const remplacante = async (m: Membre, avant: Menu, id: string, par: string | null): Promise<Choix | null> => {
    if (!par) return null
    const r = await visibleRecipe(m, par)
    return { ...r.contenu, id: r.id, choisies: avant.plats.find((p) => p.id === id)?.portions ?? 0 }
  }

  // les contrôles de bc/ sur le plan changé : rien de bloquant qui n'y était déjà
  const controle = async (m: Membre, avant: Menu, apres: Menu) => {
    const verifie = await verify(m, apres)
    const nouvelles = nouvellesBloquantes((await verify(m, avant)).errors, verifie.errors)
    if (nouvelles.length) throw new HttpError(400, nouvelles)
    return verifie.paid
  }

  // la sélection suit le plan, et l'empreinte avec : une revalidation sans changement garde la session ; appelée à l'envers, elle défait
  const suivre = async (semaineId: string, m: Membre, retiree: Suivie, ajoutee: Suivie | null) => {
    await db.query(UPSERT, [semaineId, retiree.id, m.id, retiree.portions, retiree.jour])
    if (ajoutee) await db.query(UPSERT, [semaineId, ajoutee.id, m.id, ajoutee.portions, ajoutee.jour])
  }

  const portionsDe = (menu: Menu, id: string) => menu.plats.find((p) => p.id === id)?.portions ?? 0
  // le soir du plat, en jour de la semaine comme les propositions
  const jourDe = (menu: Menu, id: string) => {
    const jour = menu.plats.find((p) => p.id === id)?.jour_cuisson
    return jour ? jourDeLaSemaine(menu.depart ?? 1, jour) : null
  }
  const appliquer = (avant: Menu, id: string, choix: Choix | null) => {
    const r = remplacerPlatT(avant, id, choix)
    if (r.erreurs.length) throw new HttpError(409, r.erreurs)
    return r.menu
  }

  // écrit si le menu n'a pas bougé depuis sa lecture, sinon défait la sélection
  const ecrire = async (semaineId: string, m: Membre, avant: Menu, apres: Menu, retiree: Suivie, ajoutee: Suivie | null) => {
    const ecrit = await db.query("update semaines set menu = $1::text::jsonb where id = $2 and menu = $3::text::jsonb returning id", [JSON.stringify(apres), semaineId, JSON.stringify(avant)])
    if (ecrit.length) return
    await suivre(semaineId, m, retiree, ajoutee && { ...ajoutee, portions: 0 })
    throw new HttpError(409, [http.semaineChangee()])
  }

  const changer = async (c: Context<Env>, semaine: string, id: string, par: string | null) => {
    const m = c.get("membre")
    const week = await weekView(m, weekParam(semaine))
    const avant = await enBase(week.id)
    const choix = await remplacante(m, avant, id, par)
    const menu = appliquer(avant, id, choix)
    const estime = await controle(m, avant, menu)
    const portions = portionsDe(avant, id)
    const jour = jourDe(avant, id)
    const ajoutee = choix && { id: choix.id, portions, jour }
    await suivre(week.id, m, { id, portions: 0, jour }, ajoutee)
    const empreinte = empreinteDe(selection(await weekView(m, week.semaine), avant.depart ?? 1))
    await ecrire(week.id, m, avant, { ...menu, estime, empreinte }, { id, portions, jour }, ajoutee)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  }

  app.put("/semaines/:semaine/plan/plats/:id", async (c) => changer(c, c.req.param("semaine"), c.req.param("id"), (await parse(c.req, z.object({ par: z.uuid() }))).par))
  app.delete("/semaines/:semaine/plan/plats/:id", async (c) => changer(c, c.req.param("semaine"), c.req.param("id"), null))
}

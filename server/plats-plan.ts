import type { Context, Hono } from "hono"
import { jourDeLaSemaine } from "../bc/calendrier.ts"
import { etapes } from "../bc/messages/etapes.ts"
import { http } from "../bc/messages/http.ts"
import type { Texte } from "../bc/messages.ts"
import { creneau } from "../bc/echange.ts"
import { servicesDe } from "../bc/passe.ts"
import { z } from "zod"
import type { Choix } from "../bc/planning.ts"
import { comblerT, sansPlatA } from "../bc/combler.ts"
import type { Repas } from "../bc/echange.ts"
import { remplacerPlatT } from "../bc/remplacement.ts"
import { nouvellesBloquantes } from "../bc/semaine.ts"
import type { Menu } from "../bc/types.ts"
import { candidatsDe, contenu } from "./candidats.ts"
import type { Cand } from "./candidats.ts"
import { Envie } from "./envies.ts"
import { HttpError, parse } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { empreinteDe, memesPlats, menuEnBase } from "./plan.ts"
import type { Semaines } from "./semaines.ts"

const refuser = (erreurs: Texte[]) => {
  if (erreurs.length) throw new HttpError(409, erreurs)
}

const envieDemandee = (c: Context<Env>) => {
  const envie = Envie.optional().safeParse(c.req.query("envie") || undefined)
  if (!envie.success) throw new HttpError(400, [http.envie()])
  return envie.data
}

type Jugee = { v: Cand; cher: boolean; tient: boolean }
// les 3 premières qui tiennent, dans le budget d'abord ; celles qui se gardent jusqu'à ces repas peuvent être loin dans l'ordre des goûts
function meilleures(libres: Cand[], juger: (v: Cand) => Jugee): Cand[] {
  const tiennent: Jugee[] = []
  for (const v of libres) if (tiennent.filter((x) => !x.cher).length < 3) tiennent.push(...[juger(v)].filter((x) => x.tient))
  return tiennent.sort((a, b) => Number(a.cher) - Number(b.cher)).slice(0, 3).map((x) => x.v)
}

type Suivie = { id: string; portions: number; jour: number | null }

// Changer un plat du plan validé pas encore commencé, sans revalider : les autres plats, la session et ses coches restent
export function routesPlatsPlan(app: Hono<Env>, s: Semaines) {
  const { db, contexte, mangeablePar, weekParam, weekView, weekResponse, selection, verifier, verify, visibleRecipe, debutDe, achetes } = s
  // une recette supprimée depuis la validation n'a plus de proposition à suivre
  // la remplaçante prend aussi le jour de cuisson du plat
  const UPSERT =
    "insert into propositions (semaine_id, recette_id, auteur_id, portions, jour_cuisson) select $1, $2, $3, $4, $5 where exists (select 1 from recettes where id = $2) on conflict (semaine_id, recette_id) do update set portions = excluded.portions, jour_cuisson = excluded.jour_cuisson"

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
  const appliquer = (avant: Menu, id: string, choix: Choix | null, debut: number) => {
    const r = remplacerPlatT(avant, id, choix, debut)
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

  type Semaine = Awaited<ReturnType<typeof weekView>>
  // des choix de la semaine attendent d'être validés : le plan ne les suit pas encore
  const enAttente = (week: Semaine, avant: Menu) => {
    const choix = selection(week, avant.depart ?? 1)
    return !memesPlats(avant, choix, empreinteDe(choix))
  }
  // l'empreinte de la sélection une fois le plan changé ; tant que des choix attendent, aucune ne correspond et valider replanifie
  const empreinteApres = async (m: Membre, week: Semaine, avant: Menu) =>
    enAttente(week, avant) ? "à valider" : empreinteDe(selection(await weekView(m, week.semaine), avant.depart ?? 1))

  const changer = async (c: Context<Env>, semaine: string, id: string, par: string | null) => {
    const m = c.get("membre")
    const week = await weekView(m, weekParam(semaine))
    const avant = await menuEnBase(db, week.id)
    const choix = await remplacante(m, avant, id, par)
    const debut = debutDe(await contexte(m, week.semaine), avant)
    const menu = (await achetes(week.id))(avant, appliquer(avant, id, choix, debut), debut)
    const estime = await controle(m, avant, menu)
    const portions = portionsDe(avant, id)
    const jour = jourDe(avant, id)
    // la remplaçante n'a que les portions des repas à venir
    const ajoutee = choix && { id: choix.id, portions: portionsDe(menu, choix.id), jour }
    await suivre(week.id, m, { id, portions: 0, jour }, ajoutee)
    await ecrire(week.id, m, avant, { ...menu, estime, empreinte: await empreinteApres(m, week, avant) }, { id, portions, jour }, ajoutee)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  }

  // 3 recettes au plus, que toutes ces personnes mangent et que le plan supporte, celles qui tiennent dans le budget d'abord
  const proposer = async (c: Context<Env>, { m, week, avant, ctx }: Avant, mangeurs: string[], essai: (choix: Choix) => { menu: Menu; erreurs: Texte[] }) => {
    const envie = envieDemandee(c)
    const verifie = await verifier(m, week.semaine)
    const actuelles = verifie(avant).errors
    const pourEux = mangeablePar(ctx.convives)
    const libres = (await candidatsDe(s)(m, ctx, week, envie, c.get("langue"))).filter((v) => !avant.plats.some((p) => !p.retire && (p.id === v.id || p.nom === v.nom)) && pourEux(v, mangeurs))
    const juger = (v: Cand) => {
      const { menu, erreurs } = essai({ ...contenu(v), id: v.id, choisies: 0 })
      refuser(erreurs)
      const { paid, errors } = verifie(menu)
      return { v, cher: paid > ctx.budget, tient: nouvellesBloquantes(actuelles, errors).length === 0 }
    }
    return c.json(meilleures(libres.slice(0, 60), juger))
  }

  const lire = async (c: Context<Env>) => {
    const m = c.get("membre")
    const week = await weekView(m, weekParam(c.req.param("semaine") ?? ""))
    return { m, week, avant: await menuEnBase(db, week.id), ctx: await contexte(m, week.semaine) }
  }
  type Avant = Awaited<ReturnType<typeof lire>>

  // ce qui peut prendre la place d'un plat du plan validé, à ses repas à lui
  app.get("/semaines/:semaine/plan/plats/:id", async (c) => {
    const a = await lire(c)
    const id = c.req.param("id")
    const debut = debutDe(a.ctx, a.avant)
    const mangeurs = a.avant.plats.filter((p) => p.id === id).flatMap(servicesDe).filter((x) => creneau(x.r) >= debut).flatMap((x) => x.mangeurs)
    return proposer(c, a, mangeurs, (choix) => remplacerPlatT(a.avant, id, choix, debut))
  })
  app.put("/semaines/:semaine/plan/plats/:id", async (c) => changer(c, c.req.param("semaine"), c.req.param("id"), (await parse(c.req, z.object({ par: z.uuid() }))).par))
  app.delete("/semaines/:semaine/plan/plats/:id", async (c) => changer(c, c.req.param("semaine"), c.req.param("id"), null))

  // Un repas resté sans plat (« rien de prévu ») se remplit depuis son jour, sans revalider
  const repasDemande = (c: Context<Env>): Repas => {
    const r = z.object({ jour: z.coerce.number().int().min(1).max(7), moment: z.enum(["midi", "soir"]) }).safeParse(c.req.param())
    if (!r.success) throw new HttpError(404, [http.semaine()])
    return r.data
  }
  const lireRepas = async (c: Context<Env>) => {
    const r = repasDemande(c)
    const a = await lire(c)
    if (enAttente(a.week, a.avant)) refuser([etapes.choixAValider()])
    return { r, a }
  }
  const combler = ({ avant, ctx }: Avant, r: Repas) => (choix: Choix) =>
    comblerT(avant, r, choix, ctx.habitues, { aujourdhui: ctx.aujourdhui, debut: debutDe(ctx, avant) })

  app.get("/semaines/:semaine/plan/repas/:jour/:moment", async (c) => {
    const { r, a } = await lireRepas(c)
    return proposer(c, a, sansPlatA(a.avant, r), combler(a, r))
  })

  app.post("/semaines/:semaine/plan/repas/:jour/:moment", async (c) => {
    const { r, a } = await lireRepas(c)
    const { m, week, avant } = a
    const { par } = await parse(c.req, z.object({ par: z.uuid() }))
    const recette = await visibleRecipe(m, par)
    const comble = combler(a, r)({ ...recette.contenu, id: recette.id, choisies: 0 })
    refuser(comble.erreurs)
    const menu = (await achetes(week.id))(avant, comble.menu, debutDe(a.ctx, avant))
    const estime = await controle(m, avant, menu)
    const suivie = { id: recette.id, portions: portionsDe(menu, recette.id), jour: jourDe(menu, recette.id) }
    await suivre(week.id, m, suivie, null)
    await ecrire(week.id, m, avant, { ...menu, estime, empreinte: await empreinteApres(m, week, avant) }, { ...suivie, portions: 0 }, null)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })
}

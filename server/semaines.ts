import type { Context, Hono } from "hono"
import { etapes } from "../bc/messages/etapes.ts"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { rayonAjout } from "../bc/ajouts.ts"
import { calibrage } from "../bc/calibrage.ts"
import { jourDeLaSemaine, jourDuPlan } from "../bc/calendrier.ts"
import { avantDepart, changements } from "../bc/changements.ts"
import { check } from "../bc/check.ts"
import { annoterSession } from "../bc/mentions.ts"
import { jonction } from "../bc/jonction.ts"
import { alertesT } from "../bc/regimes.ts"
import { absentsDe, budgetDuPlan, convivesDe, premierCreneau } from "../bc/sejours.ts"
import { rendre } from "../bc/messages.ts"
import type { Langue } from "../bc/messages.ts"
import { vue } from "../bc/problemes.ts"
import { achatParDefaut, conservationDesCourses, cuissonsDesArticles, jourDesCourses } from "../bc/peremption.ts"
import { replanifier } from "../bc/replanifier.ts"
import { consommer, plusACuisiner } from "../bc/consomme.ts"
import { commence, dejaCuit, retenir } from "../bc/cuits.ts"
import { passesDe } from "../bc/passe.ts"
import { sertInterdit } from "../bc/repas.ts"
import { menuErrors } from "../bc/schema.ts"
import { apercuSemaine, bloquantes, casesCochees, couverts, departDuPlan, etiquettesBoites, foyerChange, jourUn, moisDeLaSemaine, placardAchete, totalCourses } from "../bc/semaine.ts"
import type { Foyer, Menu, Result } from "../bc/types.ts"
import type { Foyers } from "./contexte.ts"
import { pucesDuMois } from "./envies.ts"
import type { Recettes } from "./recettes.ts"
import { dureesDuMoment } from "./durees.ts"
import { HttpError, parse } from "./http.ts"
import type { Env, Membre, Minuteur } from "./http.ts"
import { long, WEEK } from "./schemas.ts"
import type { RecetteChoisie as Choix, Recette } from "./schemas.ts"

// Une semaine lue, son plan provisoire et son rapport
export function semaineServices(s: Foyers & Recettes) {
  const { db, data, now, foyerOf, habitues, momentDe, contexte, planifie, mangeablePar } = s
  const weekParam = (value: string) => {
    if (!WEEK.test(value)) throw new HttpError(400, [http.semaineFormat()])
    return value
  }

  const semaineDuMembre = async (c: Context<Env, "/semaines/:semaine/*">) => {
    const m = c.get("membre")
    return { m, week: await weekView(m, weekParam(c.req.param("semaine"))) }
  }

  // un minuteur sonné reste servi 10 min, le temps que l'autre cuisinier le voie
  const enCours = (ms: Minuteur[]) => ms.filter((x) => Date.parse(x.fin) > now().getTime() - 10 * 60_000)

  const weekView = async (m: Membre, semaine: string) => {
    type Statut = "en_cours" | "prete" | "echec" | null
    const [w] = await db.query<{
      id: string
      semaine: string
      menu: Menu | null
      depense_reelle: number | null
      session_statut: Statut
      session_erreurs: string[]
      generation_statut: Statut
      generation_erreurs: string[]
      generation_debut: Date | null
      generation_tour: number | null
      ecartees: { nom: string; raison: string }[]
      minuteurs: Minuteur[]
      date_courses: string | null
    }>(
      "select id, semaine, menu, depense_reelle, date_courses::text as date_courses, session_statut, session_erreurs, generation_statut, generation_erreurs, generation_debut, generation_tour, ecartees, minuteurs from semaines where foyer_id = $1 and semaine = $2",
      [m.foyer_id, semaine],
    )
    if (!w) throw new HttpError(404, [http.semaine()])
    const props = await db.query<{ id: string; recette_id: string; contenu: Recette; portions: number; jour_cuisson: number | null }>(
      "select p.id, p.recette_id, r.contenu, p.portions, p.jour_cuisson from propositions p join recettes r on r.id = p.recette_id where p.semaine_id = $1 order by p.cree_le, p.id",
      [w.id],
    )
    return { ...w, menu: w.menu && (await dureesDuMoment(db, data.catalog, m.foyer_id, semaine))(w.menu), propositions: props.map((p) => ({ id: p.id, recette: { id: p.recette_id, ...p.contenu, froid: p.contenu.froid ?? false }, portions: p.portions, jour: p.jour_cuisson })) }
  }

  // Une semaine existe dès qu'on la regarde : il n'y a plus rien à déclarer avant de choisir.
  const ensureWeek = async (m: Membre, semaine: string) => {
    const foyer = await foyerOf(m)
    await db.query("insert into semaines (foyer_id, semaine, budget) values ($1, $2, $3) on conflict (foyer_id, semaine) do nothing", [m.foyer_id, semaine, budgetDuPlan(foyer.reglages.budget_max, foyer.sejour)])
    return weekView(m, semaine)
  }

  // le soir de cuisson est gardé en jour de la semaine et devient un jour du plan qui commence le jour depart : changer le jour de session ne le déplace pas
  // sans jour de cuisson, la clé est absente : l'empreinte des plans déjà validés ne bouge pas
  const selection = (week: Awaited<ReturnType<typeof weekView>>, depart: number): Choix[] =>
    week.propositions.filter((p) => p.portions > 0).map((p) => ({ ...p.recette, choisies: p.portions, ...(p.jour ? { jour_cuisson: jourDuPlan(depart, p.jour) } : {}) }))

  // Le rapport est recalculé à la lecture : il suit le catalogue, les prix et les préférences du moment.
  // foyer et historique lus une fois, pour vérifier plusieurs menus de la même semaine
  const verifier = async (m: Membre, semaine: string) => {
    const [foyer, hs, semaines, actuel] = await Promise.all([
      foyerOf(m),
      habitues(m.foyer_id),
      db.query<{ menu: Menu }>("select menu from semaines where foyer_id = $1 and semaine < $2 and menu is not null order by semaine", [m.foyer_id, semaine]),
      dureesDuMoment(db, data.catalog, m.foyer_id, semaine),
    ])
    // les convives des jours où ce plan court : il garde son jour 1 même si celui de la session change
    const household = (menu: Menu): Foyer => ({ ...foyer.reglages, exclus: [], a_eviter: [], personnes: convivesDe(hs, menu.semaine, menu.depart ?? 1) })
    const history = semaines.map((x) => x.menu)
    const { prochain } = momentDe(foyer.sejour, m)
    return (menu: Menu) => check(actuel(menu), { catalog: data.catalog, reference: data.reference, ciqual: data.ciqual, foyer: household(menu), history, debut: prochain - premierCreneau(menu.semaine, menu.depart ?? 1) })
  }
  const verify = async (m: Membre, menu: Menu) => (await verifier(m, menu.semaine))(menu)

  // les menus des semaines avant celle-ci, de la plus récente à la plus ancienne, dans la fenêtre anti-répétition
  const menusRecents = async (foyerId: string, semaine: string, limite: number) =>
    (await db.query<{ menu: Menu }>("select menu from semaines where foyer_id = $1 and semaine < $2 and menu is not null order by semaine desc limit $3", [foyerId, semaine, limite])).map((w) => w.menu)

  // les semaines passées dont on connaît le coût estimé et la dépense réelle, de la plus récente à la plus ancienne
  const calibrageDu = async (foyer_id: string, semaine: string) =>
    calibrage(
      await db.query<{ estime: number | null; depense: number | null }>(
        "select (menu->>'estime')::float8 as estime, depense_reelle as depense from semaines where foyer_id = $1 and semaine < $2 and menu is not null and depense_reelle is not null order by semaine desc",
        [foyer_id, semaine],
      ),
    )

  type Contexte = Awaited<ReturnType<typeof contexte>>
  // ses premiers jours encore au plan d'avant : ils n'ont jamais été les siens
  const dejaDuPlan = (menu: Menu) => Math.max(0, -(menu.decalage ?? 0))

  // qui manque à table depuis la validation, ou y revient : le plan validé ne change pas tout seul
  const changementsDe = (menu: Menu | null, ctx: Contexte) => {
    if (!menu || !foyerChange(menu, ctx.signature)) return []
    const depart = menu.depart ?? 1
    return changements(menu, convivesDe(ctx.habitues, menu.semaine, depart), new Map(ctx.habitues.map((h) => [h.id, h.nom])), Math.max(ctx.prochain - premierCreneau(menu.semaine, depart), dejaDuPlan(menu) * 2))
  }

  // le créneau du prochain repas dans ce plan : ceux d'avant sont passés
  const debutDe = (ctx: Pick<Contexte, "prochain">, menu: Pick<Menu, "semaine" | "depart">) => ctx.prochain - premierCreneau(menu.semaine, menu.depart ?? 1)

  // le plan sert encore un plat qu'il ne doit plus : interdit par un régime, porteur d'un allergène, ou servi après ce qu'il se garde maintenant. À refaire, même si rien d'autre n'a changé
  const perime = (menu: Menu, ctx: Contexte, errors: Result["errors"]) => errors.some((e) => e.code === "allergene" || e.code === "conservation") || !raccorde(menu, ctx) || sertInterdit(menu, convivesDe(ctx.habitues, menu.semaine, menu.depart ?? 1), data.catalog, debutDe(ctx, menu))

  const cuisinesDe = (menu: Menu, debut: number) => menu.plats.filter((p) => !p.retire && dejaCuit(menu, p, debut)).map((p) => p.id)

  // les articles cochés de la semaine : seuls ceux-là ont nourri les plats déjà cuisinés
  const achetes = async (semaineId: string) => {
    const noms = new Set((await db.query<{ nom: string }>("select nom from courses_cochees where semaine_id = $1 and coche", [semaineId])).map((x) => x.nom))
    return (avant: Menu | null, apres: Menu, debut: number) => consommer(avant, retenir(avant, apres, debut), { debut, catalogue: data.catalog, achete: (nom) => noms.has(nom) })
  }

  // il commence où finit le plan d'avant, qui a pu changer de jour depuis
  const raccorde = (menu: Menu, ctx: Contexte) => jonction(ctx.precedente, menu.semaine, menu.depart ?? 1, ctx.habitues, ctx.prochain).deja_prevus === dejaDuPlan(menu)
  // sinon ses jours ne sont plus les mêmes : les repas arrangés à la main non plus
  const arrange = (menu: Menu | null, ctx: Contexte) => (menu && !raccorde(menu, ctx) ? { ...menu, echanges: [], combles: [] } : menu)

  const replanifie = (ctx: Contexte, semaine: string, choix: Choix[], avant: Menu | null, verifie: (menu: Menu) => Result) =>
    replanifier(arrange(avant, ctx), { choix, personnes: ctx.convives, depart: ctx.depart, debut: ctx.prochain - premierCreneau(semaine, ctx.depart), peut: mangeablePar(ctx.convives), catalogue: data.catalog, planifie: (xs, convives) => planifie({ ...ctx, convives }, semaine, xs) }, verifie)

  // Les semaines importées sans quantités n'ont pas de rapport : elles servent seulement d'historique.
  // L'aperçu suit la sélection à chaque changement de portions, sans LLM : la durée y est celle des recettes mises bout à bout, le déroulé organisé est plus court.
  const weekResponse = async (m: Membre, { id, ...w }: Awaited<ReturnType<typeof weekView>>, langue: Langue) => {
    const [ctx, prix, verifiee, achats, cases, ajouts] = await Promise.all([
      contexte(m, w.semaine),
      calibrageDu(m.foyer_id, w.semaine),
      verifier(m, w.semaine),
      achetes(id),
      db.query<{ nom: string; achat: string | null; par: string | null; coche: boolean; acheter: boolean; peremption: string | null }>(
        "select c.nom, c.achat, b.nom as par, c.coche, c.acheter, c.peremption::text as peremption from courses_cochees c left join membres b on b.id = c.par where c.semaine_id = $1 order by c.le, c.nom",
        [id],
      ),
      db.query<{ id: string; nom: string; par: string | null; coche: boolean }>("select a.id, a.nom, b.nom as par, a.coche from courses_ajouts a left join membres b on b.id = a.par where a.semaine_id = $1 order by a.le, a.id", [id]),
    ])
    const choix = selection({ id, ...w }, ctx.depart)
    const plan = choix.length ? achats(w.menu, replanifie(ctx, w.semaine, choix, w.menu, verifiee), debutDe(ctx, w.menu ?? { semaine: w.semaine, depart: ctx.depart })) : null
    const verifie = plan && verifiee(plan)
    const couvre = couverts(plan, ctx.creneaux, ctx.convives)
    const budget = w.menu?.params.budget || ctx.budget
    const rapport = w.menu && menuErrors(w.menu).length === 0 ? verifiee(w.menu) : null
    const depart = departDuPlan(w.menu, ctx.depart)
    // sans date choisie, le jour habituel des courses avant la session, sinon aujourd'hui
    const achat = w.date_courses ?? achatParDefaut(rapport && w.menu, ctx.foyer.reglages.jour_courses, ctx.aujourdhui)
    const cuissons = rapport && w.menu ? cuissonsDesArticles(w.menu, data.catalog, data.reference) : new Map()
    const conservation = <L extends { nom: string }>(lignes: L[]) => conservationDesCourses(lignes, { cuissons, cat: data.catalog, ref: data.reference, achat, aujourdhui: ctx.aujourdhui })
    const courses = rapport && conservation(rapport.courses)
    const cochees = casesCochees(cases, rapport, cuissons, achat, rapport && w.menu ? plusACuisiner(w.menu, debutDe(ctx, w.menu), data.catalog) : undefined)
    return {
      ...w,
      // les dates du séjour, null à la maison ; les repas où il manque quelqu'un ; ce qui a changé à table depuis la validation
      sejour: ctx.foyer.sejour,
      absents: absentsDe(ctx.habitues, w.semaine, depart),
      changements: changementsDe(w.menu, ctx).map((x) => ({ ...x, textes: rendre(x.textes, langue) })),
      // ce qu'il reste au frigo quand toute la maison part
      avant_depart: rapport && courses && w.menu && !ctx.foyer.sejour ? avantDepart({ menu: w.menu, rapport: { ...rapport, courses }, coches: cochees, achat, habitues: ctx.habitues, prochain: ctx.prochain, catalogue: data.catalog }) : null,
      // les ingrédients des étapes marqués à la lecture : une session déjà en base les gagne sans être replanifiée
      menu: w.menu && annoterSession(w.menu, data.catalog, data.reference),
      // relues à chaque lecture : une idée déjà choisie suit les profils du moment
      propositions: w.propositions.map((p) => ({ ...p, alertes: rendre(alertesT(p.recette, ctx.convives, data.catalog), langue) })),
      objectif: ctx.objectif,
      // le pas des portions : le besoin le plus fréquent d'un repas
      pas: ctx.pas,
      // les envies d'un toucher pour proposer la semaine (POST /proposer { envie }), dans l'ordre de la saison
      envies: pucesDuMois(moisDeLaSemaine(w.semaine, ctx.foyer.reglages.pays), langue),
      budget,
      // facteur appliqué au coût de l'aperçu, et le nombre de semaines sur lesquelles il repose
      calibrage: prix,
      portions: choix.reduce((s, r) => s + r.choisies, 0),
      foyer_change: foyerChange(w.menu, ctx.signature) || (!!w.menu && perime(w.menu, ctx, rapport?.errors ?? [])),
      // jour 1 des jours du plan (1 lundi … 7 dimanche) et sa date
      depart,
      debut_plan: jourUn(w.semaine, depart),
      // ses premiers jours encore servis par le plan d'avant, et les jours sans plan entre les deux
      ...jonction(ctx.precedente, w.semaine, depart, ctx.habitues, ctx.prochain),
      apercu: plan && verifie && apercuSemaine({ semaine: w.semaine, plan, verifie, facteur: prix.facteur, choix, couverts: couvre, budget, depart: ctx.depart, reglages: ctx.foyer.reglages, personnes: ctx.convives, data, langue }),
      // par ligne, si elle tient des courses à sa première cuisson, le jour à partir duquel l'acheter et sa dernière cuisson (limite de la date d'emballage)
      rapport: rapport && {
        ...rapport,
        errors: rapport.errors.map((e) => vue(e, langue)),
        warnings: rapport.warnings.map((e) => vue(e, langue)),
        courses: courses ?? [],
        placard: conservation(placardAchete(rapport, cases)),
      },
      date_courses: achat,
      // le jour où elles se font vraiment : avant lui, ni dépense ni restes
      courses_prevues: w.menu && (w.date_courses ?? jourDesCourses(w.menu, ctx.foyer.reglages.jour_courses)),
      // les plats déjà cuisinés : l'app prévient avant d'en retirer un
      cuisines: w.menu ? cuisinesDe(w.menu, debutDe(ctx, w.menu)) : [],
      cochees,
      // le rayon d'un ajout à la main se déduit du catalogue à chaque lecture, rien n'est stocké
      ajouts: ajouts.map((a) => ({ ...a, rayon: rayonAjout(a.nom, data.catalog) })),
      total_courses: rapport && totalCourses(rapport, cases),
      restes: rapport?.restes ?? [],
      // une semaine importée sans quantités n'a pas d'étiquettes
      etiquettes: rapport && w.menu ? etiquettesBoites(w.menu, data.catalog) : [],
      minuteurs: enCours(w.minuteurs),
    }
  }

  // jour : le jour de la semaine (1 lundi … 7 dimanche) où la recette est cuisinée le soir, null pour la session, absent pour le garder
  const fixerPortions = (m: Membre, semaineId: string, recetteId: string, portions: number, jour?: number | null) =>
    db.query(
      `insert into propositions (semaine_id, recette_id, auteur_id, portions, jour_cuisson) values ($1, $2, $3, $4, $5)
       on conflict (semaine_id, recette_id) do update set portions = excluded.portions, jour_cuisson = case when $6 then excluded.jour_cuisson else propositions.jour_cuisson end`,
      [semaineId, recetteId, m.id, portions, jour ?? null, jour !== undefined],
    )

  // Un plat déjà mangé ou commencé a été cuisiné : son soir ne change plus. soirs : le jour de la semaine demandé par recette, absent s'il ne change pas
  const soirsFiges = async (m: Membre, menu: Menu | null, soirs: Map<string, number | null | undefined>) => {
    if (!menu) return
    const { sejour } = await foyerOf(m)
    const debut = debutDe(momentDe(sejour, m), menu)
    const soirDe = (p: Menu["plats"][number]) => (p.jour_cuisson ? jourDeLaSemaine(menu.depart ?? 1, p.jour_cuisson) : null)
    const figes = menu.plats.filter((p) => ![undefined, soirDe(p)].includes(soirs.get(p.id)) && (passesDe(p, debut).length || commence(menu, p.id)))
    if (figes.length) throw new HttpError(409, figes.map((p) => (passesDe(p, debut).length ? etapes.soirMange : etapes.commencee)(p.nom)))
  }

  const ecarterIdee = async (semaineId: string, recette: { id: string; nom: string }, raison: string) => {
    const [retiree] = await db.query("delete from propositions where semaine_id = $1 and recette_id = $2 returning id", [semaineId, recette.id])
    if (!retiree) throw new HttpError(404, [http.recetteAbsenteSemaine()])
    await db.query("update semaines set ecartees = ecartees || $1::text::jsonb where id = $2", [JSON.stringify([{ nom: recette.nom, raison: raison.trim() }]), semaineId])
  }

  return { weekParam, replanifie, enCours, weekView, semaineDuMembre, ensureWeek, selection, fixerPortions, ecarterIdee, verifier, verify, menusRecents, bloquantes, changementsDe, weekResponse, debutDe, achetes, perime, soirsFiges }
}
export type Semaines = Foyers & Recettes & ReturnType<typeof semaineServices>

export function routesSemaines(app: Hono<Env>, { visibleRecipe, weekParam, weekView, ensureWeek, weekResponse, fixerPortions, soirsFiges, ecarterIdee }: Semaines) {
  app.get("/semaines/:semaine", async (c) => {
    const m = c.get("membre")
    return c.json(await weekResponse(m, await ensureWeek(m, weekParam(c.req.param("semaine"))), c.get("langue")))
  })

  // Choisir une recette, c'est lui donner des portions ; 0 la retire de la sélection sans la retirer des idées de la semaine.
  // jour : le jour de la semaine (1 lundi … 7 dimanche) où elle est cuisinée pour le dîner au lieu de la session, null pour revenir à la session
  app.put("/semaines/:semaine/recettes/:id", async (c) => {
    const m = c.get("membre")
    const week = await ensureWeek(m, weekParam(c.req.param("semaine")))
    const row = await visibleRecipe(m, c.req.param("id"))
    const body = await parse(c.req, z.object({ portions: z.number().int().min(0).max(40), jour: z.number().int().min(1).max(7).nullable().optional() }))
    await soirsFiges(m, week.menu, new Map([[row.id, body.jour]]))
    await fixerPortions(m, week.id, row.id, body.portions, body.jour)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })

  // Écarter une idée : elle quitte la semaine (pas la bibliothèque), son nom et la raison nourrissent les prochains prompts.
  app.delete("/semaines/:semaine/recettes/:id", async (c) => {
    const m = c.get("membre")
    const week = await weekView(m, weekParam(c.req.param("semaine")))
    const row = await visibleRecipe(m, c.req.param("id"))
    const { raison } = await parse(c.req, z.object({ raison: long.default("") }).default({ raison: "" }))
    await ecarterIdee(week.id, { id: row.id, nom: row.contenu.nom }, raison)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })
}

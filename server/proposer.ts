import type { Hono } from "hono"
import type { Langue } from "../bc/messages.ts"
import { http } from "../bc/messages/http.ts"
import { exigerQuelquun } from "./presences.ts"
import { z } from "zod"
import { etapesIncoherentes } from "../bc/autonomie.ts"
import { pasPossibles } from "../bc/planning.ts"
import { chercher } from "../bc/recherche.ts"
import { aEssayer, classer, composer } from "../bc/proposition.ts"
import type { Candidat, Role } from "../bc/proposition.ts"
import { lisible } from "../bc/problemes.ts"
import type { Menu, Result } from "../bc/types.ts"
import type { Texte } from "../bc/messages.ts"
import type { ContexteSemaine as Contexte } from "./contexte.ts"
import { HttpError, parse } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { Envie, goutDuFoyer, rangsDuFoyer } from "./envies.ts"
import { equipementDuFoyer } from "./partage.ts"
import type { Recette } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// à partir de là, une recette est parmi les 40 % du foyer les mieux rangées sur l'envie « boîte »
const SEUIL_BOITE = 0.6

// La semaine proposée, sans LLM : les favoris du foyer puis le catalogue, dans le budget, sans erreur bloquante et sans repas oublié.
// La génération (idees.ts) reste le secours quand rien ne convient.
export function routesProposer(app: Hono<Env>, s: Semaines) {
  const { db, data, contexte, planifie, mangeable, recettesVues, weekParam, weekView, ensureWeek, weekResponse, verifier, menusRecents, bloquantes, visibleRecipe } = s
  type Semaine = Awaited<ReturnType<typeof weekView>>
  type Vue = Awaited<ReturnType<typeof recettesVues>>[number]
  type Cand = Vue & Candidat

  // les recettes que la semaine peut servir, des préférées aux autres : mangeables par le foyer, cuisinables avec son équipement, ni mangées récemment ni écartées cette semaine
  const candidats = async (m: Membre, ctx: Contexte, week: Semaine, envie?: string, langue: Langue = "fr") => {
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
      })),
      envie ? (id) => rangs[id]?.[envie] : undefined,
      affinite,
    )
  }

  type Gardee = { id: string; contenu: Recette; portions: number }
  const choisie = (c: Gardee) => ({ ...c.contenu, id: c.id, choisies: c.portions })

  // une sélection tient si elle passe le budget, sans erreur bloquante ni repas sans plat
  const tient = (verifie: (menu: Menu) => Result, ctx: Contexte, semaine: string, choix: Gardee[]) => {
    const menu = planifie(ctx, semaine, choix.map(choisie))
    const r = verifie(menu)
    return r.paid <= ctx.foyer.reglages.budget_max && bloquantes(r.errors).length === 0 && menu.non_couverts?.length === 0
  }

  const contenu = (v: Vue): Recette => ({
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

  // Quelqu'un emporte son repas : 2 plats qui se mettent en boîte. L'envie « boîte » de Jev est la moins fiable (AUC 0,83) : elle est croisée avec
  // la conservation (3 jours au frigo au moins) et, si l'un d'eux n'a pas de micro-ondes, un plat qui se mange froid.
  const rolesDuFoyer = async (m: Membre, ctx: Contexte): Promise<Role<Cand>[]> => {
    const emporteurs = ctx.convives.filter((p) => p.repas.includes("emporter"))
    if (!emporteurs.length) return []
    const rangs = await rangsDuFoyer(db, m.foyer_id)
    const froid = emporteurs.some((p) => !p.micro_ondes)
    const rangBoite = (id: string) => rangs[id]?.boite ?? 0
    const servable = (v: Cand) => !froid || v.froid
    return [{ id: "boite", n: 2, convient: (v) => rangBoite(v.id) >= SEUIL_BOITE && v.frigo_jours >= 3 && servable(v) }]
  }

  // 4 à 6 plats selon l'objectif, au moins une portion par pas
  const nombrePlats = (ctx: Contexte) => Math.max(1, Math.min(6, Math.ceil(ctx.objectif / 5), Math.floor(ctx.objectif / ctx.pas)))

  // sans envie d'un toucher, les aimées jamais cuisinées prennent toutes les places après les boîtes, même à plusieurs de la même cuisine
  const roles = async (m: Membre, ctx: Contexte, envie?: string): Promise<Role<Cand>[]> => [...(await rolesDuFoyer(m, ctx)), ...(envie ? [] : [{ id: "a_essayer", n: nombrePlats(ctx), convient: aEssayer }])]

  // une sélection qui tient, en partant de `departs` : objectif et budget portent sur ce qui s'ajoute aux gardées
  const rechercher = async (m: Membre, ctx: Contexte, semaine: string, o: { departs: Cand[][]; reserve: Cand[]; objectif: number; gardees: Gardee[] }) => {
    const verifie = await verifier(m, semaine)
    const evaluer = (choix: { plat: Cand; portions: number }[]) => {
      const menu = planifie(ctx, semaine, [...o.gardees, ...choix.map((c) => ({ id: c.plat.id, contenu: contenu(c.plat), portions: c.portions }))].map(choisie))
      const r = verifie(menu)
      return { menu, cout: r.paid, bloquantes: bloquantes(r.errors) }
    }
    const n = o.departs[0].length
    // jamais moins des deux tiers des plats voulus (moins seulement si le catalogue n'en a pas plus)
    const min = Math.min(Math.ceil((2 * n) / 3), o.reserve.length)
    return chercher({ objectif: o.objectif, pas: pasPossibles(ctx.convives, ctx.debut, ctx.depart), budget: ctx.foyer.reglages.budget_max, evaluer }, o.departs, o.reserve, min)
  }

  const aucune = (raison: Texte) => new HttpError(422, [http.aucuneSemaineTient(raison)], raison)

  // la première sélection qui tient : les aimées et les boîtes d'abord, sinon une autre combinaison, avec des plats qui se congèlent au besoin
  const semaineProposee = async (m: Membre, ctx: Contexte, semaine: string, cs: Cand[], envie?: string) => {
    const voulus = await roles(m, ctx, envie)
    const { plats, role } = composer(cs, nombrePlats(ctx), voulus)
    const congelables = composer(cs.filter((c) => c.congelable), nombrePlats(ctx), voulus)
    const r = await rechercher(m, ctx, semaine, { departs: [plats, congelables.plats], reserve: cs, objectif: ctx.objectif, gardees: [] })
    if ("blocage" in r) throw aucune(r.blocage)
    const choix = r.choix.map((c) => ({ id: c.plat.id, contenu: contenu(c.plat), portions: c.portions }))
    const boites = { ...congelables.role, ...role }
    return { choix, boites: choix.filter((x) => boites[x.id] === "boite").map((x) => x.id) }
  }

  const choisir = (semaineId: string, recetteId: string, auteurId: string, portions: number) =>
    db.query(
      "insert into propositions (semaine_id, recette_id, auteur_id, portions) values ($1, $2, $3, $4) on conflict (semaine_id, recette_id) do update set portions = excluded.portions",
      [semaineId, recetteId, auteurId, portions],
    )

  // Remplace la sélection de la semaine par une semaine complète
  app.post("/semaines/:semaine/proposer", async (c) => {
    const m = c.get("membre")
    const week = await ensureWeek(m, weekParam(c.req.param("semaine")))
    const ctx = await contexte(m, week.semaine)
    exigerQuelquun(ctx)
    // une envie d'un toucher (« réconfortant »…) : les recettes les mieux rangées dessus passent devant, budget et régimes tiennent toujours
    const { envie } = await parse(c.req, z.object({ envie: Envie.optional() }).default({}))
    const proposee = await semaineProposee(m, ctx, week.semaine, await candidats(m, ctx, week, envie), envie)
    await db.query("update propositions set portions = 0 where semaine_id = $1", [week.id])
    // une à une : cree_le garde l'ordre des candidates, qui fait celui de la sélection
    for (const x of proposee.choix) await choisir(week.id, x.id, m.id, x.portions)
    // les plats retenus pour les boîtes, que l'app annonce
    return c.json({ ...(await weekResponse(m, await weekView(m, week.semaine), c.get("langue"))), pour_les_boites: proposee.boites })
  })

  // k plats hors de la sélection, les aimées du foyer d'abord (en variant les cuisines), puis le reste en réserve pour alléger
  const aimeesDabord = (cs: Cand[], gardees: { id: string }[], k: number) => {
    const libres = cs.filter((v) => !gardees.some((g) => g.id === v.id))
    const aimees = libres.filter((v) => v.avis_foyer !== null || v.top)
    const autres = libres.filter((v) => !aimees.includes(v))
    const pris = k > 0 ? [...composer(aimees, k).plats, ...autres].slice(0, k) : []
    return { pris, reserve: [...aimees, ...autres].filter((v) => !pris.includes(v)) }
  }

  // Après Découvrir : les plats déjà choisis restent avec leurs portions, les aimées du foyer comblent ce qui manque à l'objectif (le catalogue seulement à défaut)
  // les plats à ajouter aux gardées pour atteindre l'objectif, dans le budget ; aucun quand la semaine est déjà complète
  const complement = async (m: Membre, ctx: Contexte, week: Semaine, gardees: Gardee[]) => {
    const reste = ctx.objectif - gardees.reduce((n, g) => n + g.portions, 0)
    const k = Math.min(Math.max(1, nombrePlats(ctx) - gardees.length), Math.floor(reste / ctx.pas))
    if (k <= 0) return []
    const { pris, reserve } = aimeesDabord(await candidats(m, ctx, week), gardees, k)
    const r = await rechercher(m, ctx, week.semaine, { departs: [pris], reserve: [...pris, ...reserve], objectif: reste, gardees })
    if ("blocage" in r) throw aucune(r.blocage)
    return r.choix.map((c) => ({ id: c.plat.id, nom: c.plat.nom, contenu: contenu(c.plat), portions: c.portions }))
  }

  // un plat gardé qui porte une allergie : aucun ajout ne rattrape la semaine, et la sortie est de corriger ce plat, pas un réglage
  const refuserAllergies = async (m: Membre, ctx: Contexte, semaine: string, gardees: Gardee[]) => {
    const { errors } = (await verifier(m, semaine))(planifie(ctx, semaine, gardees.map(choisie)))
    const allergies = errors.filter((e) => e.code === "allergene")
    if (allergies.length) throw new HttpError(422, allergies.map(lisible))
  }

  app.post("/semaines/:semaine/completer", async (c) => {
    const m = c.get("membre")
    const week = await weekView(m, (await ensureWeek(m, weekParam(c.req.param("semaine")))).semaine)
    const gardees = week.propositions.filter((p) => p.portions > 0).map((p) => ({ id: p.recette.id, contenu: p.recette as Recette, portions: p.portions }))
    const ctx = await contexte(m, week.semaine)
    exigerQuelquun(ctx)
    await refuserAllergies(m, ctx, week.semaine, gardees)
    const ajout = await complement(m, ctx, week, gardees)
    for (const x of ajout) await choisir(week.id, x.id, m.id, x.portions)
    return c.json({ ...(await weekResponse(m, await weekView(m, week.semaine), c.get("langue"))), ajoutees: ajout.map((x) => x.nom) })
  })

  const selectionnee = (week: Semaine, id: string) => {
    const p = week.propositions.find((x) => x.recette.id === id && x.portions > 0)
    if (!p) throw new HttpError(404, [http.recetteAbsenteSelection()])
    return p
  }

  // les 3 premières qui tiennent à la place de l'ancienne, parmi 12 candidates au plus
  const alternatives = async (m: Membre, ctx: Contexte, week: Semaine, ancienne: { id: string; portions: number }, envie?: string, langue: Langue = "fr") => {
    const choisies = week.propositions.filter((p) => p.portions > 0)
    const autres = choisies.filter((p) => p.recette.id !== ancienne.id).map((p) => ({ id: p.recette.id, contenu: p.recette, portions: p.portions }))
    const libres = (await candidats(m, ctx, week, envie, langue)).filter((v) => !choisies.some((p) => p.recette.id === v.id)).slice(0, 12)
    const verifie = await verifier(m, week.semaine)
    const trouvees: Cand[] = []
    for (const v of libres) if (trouvees.length < 3 && tient(verifie, ctx, week.semaine, [...autres, { id: v.id, contenu: contenu(v), portions: ancienne.portions }])) trouvees.push(v)
    return trouvees
  }

  // 2 ou 3 recettes qui peuvent prendre la place d'un plat choisi, à portions égales, sans casser la semaine
  // le plat choisi à remplacer, dans la semaine du membre
  const aRemplacer = async (m: Membre, semaine: string, id: string) => {
    const week = await weekView(m, weekParam(semaine))
    return { week, ancienne: selectionnee(week, id) }
  }

  // un plat du plan validé dont la recette a été supprimée depuis n'est plus dans la sélection, mais se remplace encore
  const auPlan = (week: Semaine, id: string) => {
    const plat = week.menu?.plats.find((p) => p.id === id)
    if (!plat) throw new HttpError(404, [http.recetteAbsenteSelection()])
    return plat.portions
  }
  const aChanger = (week: Semaine, id: string) => ({ id, portions: week.propositions.find((x) => x.recette.id === id && x.portions > 0)?.portions ?? auPlan(week, id) })

  app.get("/semaines/:semaine/remplacer/:id", async (c) => {
    const m = c.get("membre")
    const week = await weekView(m, weekParam(c.req.param("semaine")))
    const ancienne = aChanger(week, c.req.param("id"))
    const envie = Envie.optional().safeParse(c.req.query("envie") || undefined)
    if (!envie.success) throw new HttpError(400, [http.envie()])
    return c.json(await alternatives(m, await contexte(m, week.semaine), week, ancienne, envie.data, c.get("langue")))
  })

  app.post("/semaines/:semaine/remplacer/:id", async (c) => {
    const m = c.get("membre")
    const { week, ancienne } = await aRemplacer(m, c.req.param("semaine"), c.req.param("id"))
    const { par } = await parse(c.req, z.object({ par: z.uuid() }))
    const nouvelle = await visibleRecipe(m, par)
    await db.query("update propositions set portions = 0 where id = $1", [ancienne.id])
    await choisir(week.id, nouvelle.id, m.id, ancienne.portions)
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })
}

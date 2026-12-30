import { http } from "../bc/messages/http.ts"
import { randomUUID } from "node:crypto"
import type { Hono } from "hono"
import { z } from "zod"
import { relacher } from "../bc/consomme.ts"
import { echangerT } from "../bc/echange.ts"
import { bloquantes, jourUn, nouvellesBloquantes } from "../bc/semaine.ts"
import { annoterSession } from "../bc/mentions.ts"
import type { Langue } from "../bc/messages.ts"
import { lisible } from "../bc/problemes.ts"
import type { Probleme } from "../bc/problemes.ts"
import type { Menu } from "../bc/types.ts"
import type { ContexteSemaine } from "./contexte.ts"
import type { Db } from "./db.ts"
import { hash, HttpError, parse } from "./http.ts"
import type { Env, Membre, Minuteur } from "./http.ts"
import { exigerQuelquun } from "./presences.ts"
import { text } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// l'étape telle qu'avant sa structure, clés dans l'ordre relu de Postgres : l'empreinte des plans déjà validés ne bouge pas
const sansStructure = (e: object) => Object.fromEntries(Object.entries(e).filter(([k]) => k !== "gestes" && k !== "minuteurs"))
// une recette du menu modifiée depuis le plan change l'empreinte, pas la structure dérivée de ses étapes
export const empreinteDe = (choix: { etapes: object[] }[]) => hash(JSON.stringify(choix.map((r) => ({ ...r, etapes: r.etapes.map(sansStructure) }))))

// le menu enregistré vient des mêmes recettes aux mêmes portions : un plan sans empreinte ne compare que les portions
export const memesPlats = (menu: Menu | null, choix: { id: string; choisies: number }[], empreinte: string) =>
  menu?.empreinte ? menu.empreinte === empreinte : menu?.plats.length === choix.length && choix.every((r) => menu.plats.some((p) => p.id === r.id && p.portions === r.choisies))

const memeSelection = (menu: Menu | null, choix: { id: string; choisies: number }[], empreinte: string, signature: string) => memesPlats(menu, choix, empreinte) && (menu?.signature ?? signature) === signature

// le menu tel qu'en base, sans les marques de lecture : comparé à l'écriture, un changement de l'autre téléphone entre-temps se voit
export const menuEnBase = async (db: Db, semaineId: string) => {
  const [{ menu }] = await db.query<{ menu: Menu | null }>("select menu from semaines where id = $1", [semaineId])
  if (!menu) throw new HttpError(409, [http.aucunPlan()])
  return menu
}

// Valider le plan de la semaine : une semaine déjà validée est replanifiée en gardant ses étapes cochées et ses repas échangés
// Un nouveau plan qui a des erreurs bloquantes est refusé, comme dans l'application : l'assistant passe par ici aussi
export async function valider(s: Semaines, m: Membre, week: Awaited<ReturnType<Semaines["weekView"]>>, langue: Langue) {
  const ctx = await s.contexte(m, week.semaine)
  // déjà validée, une semaine où plus personne n'est là reste lisible ; rien de neuf ne s'y planifie
  exigerQuelquun(ctx)
  const choix = s.selection(week, ctx.depart)
  if (choix.length === 0) throw new HttpError(409, [http.aucuneRecetteChoisie()])
  // revalider sans rien changer garde le déroulé et ce qui est déjà coché ; un plan d'avant le lot 3 n'a pas de signature et compte comme inchangé
  const inchange = await rienDeNeuf(s, m, week.menu, choix, ctx)
  if (!inchange) await enregistrerPlan(s, m, week.semaine, ctx)
  return { ...(await s.weekResponse(m, inchange ? week : await s.weekView(m, week.semaine), langue)), inchange }
}

// un plan inchangé ne se rejoue pas, sauf s'il sert ce qu'il ne doit plus : un régime qui a changé puis repris sa forme laisse la même signature
const rienDeNeuf = async (s: Semaines, m: Membre, menu: Menu | null, choix: Selection, ctx: ContexteSemaine) =>
  !!menu && memeSelection(menu, choix, empreinteDe(choix), ctx.signature) && !s.perime(menu, ctx, (await s.verify(m, menu)).errors)

const refuser = (erreurs: Probleme[]) => {
  if (erreurs.length) throw new HttpError(409, erreurs.map(lisible))
}

// un premier plan fait une fois ses jours commencés ; le refaire n'y change rien
const enRoute = (avant: Menu | null, menu: Menu, ctx: ContexteSemaine) => ((avant ? avant.en_route : jourUn(menu.semaine, ctx.depart, ctx.deja_prevus) <= ctx.aujourdhui) ? { en_route: true } : {})

// le jour de la première validation : les courses ne se font pas avant
const valideLe = (avant: Menu | null, ctx: ContexteSemaine) => {
  const jour = avant ? avant.valide_le : ctx.aujourdhui
  return jour ? { valide_le: jour } : {}
}

type Selection = ReturnType<Semaines["selection"]>
type Semaine = Awaited<ReturnType<Semaines["weekView"]>>
// faux si le menu a bougé depuis sa lecture : une étape cochée ou une recette modifiée entre-temps sur l'autre téléphone n'est pas perdue
const ecrire = async (s: Semaines, m: Membre, week: Semaine, ctx: ContexteSemaine): Promise<boolean> => {
  const choix = s.selection(week, ctx.depart)
  const [verifie, achats, [{ menu: avant }]] = await Promise.all([s.verifier(m, week.semaine), s.achetes(week.id), s.db.query<{ menu: Menu | null }>("select menu from semaines where id = $1", [week.id])])
  const menu = achats(avant, s.replanifie(ctx, week.semaine, choix, avant, verifie), s.debutDe(ctx, avant ?? { semaine: week.semaine, depart: ctx.depart }))
  const { errors, paid } = verifie(menu)
  refuser(bloquantes(errors))
  const ecrit = await s.db.query(
    "update semaines set menu = $1::text::jsonb, session_statut = 'prete', session_erreurs = '[]' where id = $2 and menu is not distinct from $3::text::jsonb returning id",
    [JSON.stringify({ ...menu, signature: ctx.signature, empreinte: empreinteDe(choix), ...enRoute(avant, menu, ctx), ...valideLe(avant, ctx), estime: paid }), week.id, avant && JSON.stringify(avant)],
  )
  return ecrit.length > 0
}
const enregistrerPlan = async (s: Semaines, m: Membre, semaine: string, ctx: ContexteSemaine) => {
  // chaque essai relit la semaine : ses recettes ont pu changer avec le menu
  for (let essai = 0; essai < 3; essai++) if (await ecrire(s, m, await s.weekView(m, semaine), ctx)) return
  throw new HttpError(409, [http.semaineChangee()])
}

// Valider le plan, puis cuisiner ensemble les étapes des recettes
export function routesPlan(app: Hono<Env>, s: Semaines) {
  const { db, data, now, weekParam, weekView, semaineDuMembre, weekResponse, verify, enCours } = s
  // Valider enregistre le menu et ses étapes, celles des recettes mises bout à bout ; revalider après un changement garde les coches et les repas échangés.
  app.post("/semaines/:semaine/plan", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    return c.json(await valider(s, m, week, c.get("langue")))
  })

  // Échanger deux repas du plan validé (un dîner dehors mardi…) : mêmes plats et portions, donc mêmes courses et même session
  app.patch("/semaines/:semaine/plan", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const repas = z.object({ jour: z.number().int().min(1).max(7), moment: z.enum(["midi", "soir"]) })
    const { a, b } = await parse(c.req, z.object({ a: repas, b: repas }))
    const avant = await menuEnBase(db, week.id)
    const r = echangerT(avant, a, b, data.catalog, s.debutDe(await s.contexte(m, week.semaine), avant))
    if (r.erreurs.length) throw new HttpError(400, r.erreurs)
    // les contrôles de bc/ sur le plan échangé : rien de bloquant qui n'y était déjà
    const nouvelles = nouvellesBloquantes((await verify(m, avant)).errors, (await verify(m, r.menu)).errors)
    if (nouvelles.length) throw new HttpError(400, nouvelles)
    // seuls les repas bougent : une étape cochée en même temps sur l'autre téléphone n'est pas écrasée ; un plan refait entre-temps, non plus
    const ecrit = await db.query("update semaines set menu = menu || jsonb_build_object('plats', $1::text::jsonb, 'non_couverts', $2::text::jsonb, 'echanges', $3::text::jsonb, 'combles', $4::text::jsonb) where id = $5 and menu->'plats' = $6::text::jsonb returning id", [
      JSON.stringify(r.menu.plats),
      JSON.stringify(r.menu.non_couverts),
      JSON.stringify(r.menu.echanges),
      JSON.stringify(r.menu.combles ?? []),
      week.id,
      JSON.stringify(avant.plats),
    ])
    if (!ecrit.length) throw new HttpError(409, [http.semaineChangee()])
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })

  // décochée par erreur, l'étape n'avait rien pris dans les courses
  const rendre = async (m: Membre, week: { id: string; semaine: string }, menu: Menu) => {
    if (!menu.consommes) return
    const reste = relacher(menu, s.debutDe(await s.contexte(m, week.semaine), menu))
    await db.query("update semaines set menu = jsonb_set(menu, '{consommes}', $1::text::jsonb) where id = $2 and menu = $3::text::jsonb", [JSON.stringify(reste), week.id, JSON.stringify(menu)])
  }

  app.patch("/semaines/:semaine/session/:n", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const n = Number(c.req.param("n"))
    const steps = week.menu?.session ?? []
    if (!(Number.isInteger(n) && n >= 1 && n <= steps.length)) throw new HttpError(400, [http.etapeEntre(steps.length)])
    const body = await parse(c.req, z.object({ fait: z.boolean() }))
    // n'importe qui coche n'importe quelle étape ; jsonb_set est atomique : deux téléphones qui touchent deux étapes ne s'écrasent pas
    // par et le : l'autre téléphone voit qui l'a faite et devine sur quelle recette il est
    const [row] = await db.query(`update semaines set menu = jsonb_set(menu, $1::text[], (menu #> $1::text[]) || $2::text::jsonb) where id = $3 returning menu`, [
      `{session,${n - 1}}`,
      JSON.stringify({ fait: body.fait, par: body.fait ? m.nom : null, le: body.fait ? now().toISOString() : null }),
      week.id,
    ])
    if (!body.fait) await rendre(m, week, row.menu)
    return c.json({ session: annoterSession(row.menu, data.catalog, data.reference).session })
  })

  app.post("/semaines/:semaine/minuteurs", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    // plat et etape : la cuisson qu'il surveille, finie quand il sonne
    const Duree = z.number().positive().max(24 * 60)
    // fin : un minuteur remis garde la sienne, quelle que soit l'heure du téléphone
    const Fin = z.iso.datetime().refine((x) => Date.parse(x) <= now().getTime() + 24 * 3_600_000)
    const body = await parse(c.req, z.object({ nom: text, minutes: Duree, fin: Fin.optional(), plat: z.string().max(100).optional(), etape: z.number().int().min(1).optional() }))
    const lien = body.plat && body.etape ? { plat: body.plat, etape: body.etape } : {}
    const minuteur: Minuteur = { id: randomUUID(), nom: body.nom, fin: body.fin ?? new Date(now().getTime() + body.minutes * 60_000).toISOString(), par: m.nom, ...lien }
    // ajout atomique : deux minuteurs lancés en même temps ne s'écrasent pas
    const [row] = await db.query<{ minuteurs: Minuteur[] }>("update semaines set minuteurs = minuteurs || $1::text::jsonb where id = $2 returning minuteurs", [
      JSON.stringify([minuteur]),
      week.id,
    ])
    return c.json({ minuteurs: enCours(row.minuteurs) }, 201)
  })

  app.delete("/semaines/:semaine/minuteurs/:id", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const [row] = await db.query<{ minuteurs: Minuteur[] }>(
      `update semaines set minuteurs = coalesce((select jsonb_agg(x) from jsonb_array_elements(minuteurs) x where x->>'id' <> $1), '[]')
       where id = $2 and minuteurs @> jsonb_build_array(jsonb_build_object('id', $1::text)) returning minuteurs`,
      [c.req.param("id"), week.id],
    )
    if (!row) throw new HttpError(404, [http.minuteur()])
    return c.json({ minuteurs: enCours(row.minuteurs) })
  })
}

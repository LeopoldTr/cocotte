import { randomUUID } from "node:crypto"
import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { rayonAjout } from "../bc/ajouts.ts"
import { jourParis } from "../bc/calendrier.ts"
import { consommesDe } from "../bc/consomme.ts"
import { cuissonsDesArticles, derniereCuisson, plageDesDates } from "../bc/peremption.ts"
import { menuErrors } from "../bc/schema.ts"
import { peremptionDe } from "../bc/semaine.ts"
import { HttpError, parse } from "./http.ts"
import type { Env } from "./http.ts"
import type { Menu } from "../bc/types.ts"
import { text } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// peremption : la date lue sur l'emballage, gardée tant que la case reste cochée ; absente, celle déjà notée reste
const Coche = z.object({ coche: z.boolean(), achat: text.optional(), acheter: z.boolean().optional(), peremption: z.iso.date().nullable().optional() })

const valide = (menu: Menu | null): menu is Menu => !!menu && !menuErrors(menu).length

// La dépense réelle et la liste de courses partagée
export function routesCourses(app: Hono<Env>, { db, data, now, weekParam, weekView, weekResponse, semaineDuMembre }: Semaines) {
  // une date que le calendrier de l'application sait afficher
  const plausible = (d: string) => {
    const { min, max } = plageDesDates(jourParis(now()))
    if (d < min || d > max) throw new HttpError(400, [http.dateHorsPlage(min, max)])
  }

  // après la session, les courses ne nourrissent plus la semaine : tout « se garderait » à tort
  const dateDeCourses = (menu: Menu | null, date: string) => {
    plausible(date)
    const cuisson = valide(menu) ? derniereCuisson(menu) : null
    if (cuisson && date > cuisson) throw new HttpError(400, [http.coursesApresCuisson(date, cuisson)])
  }

  app.put("/semaines/:semaine/depense", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const body = await parse(c.req, z.object({ montant: z.number().positive() }))
    await db.query("update semaines set depense_reelle = $1 where id = $2", [body.montant, week.id])
    return c.json({ depense_reelle: body.montant })
  })

  // Le jour prévu des courses, dont dépend ce qui peut s'acheter d'avance ; null revient au défaut (jour habituel des courses, sinon aujourd'hui)
  app.put("/semaines/:semaine/date-courses", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const body = await parse(c.req, z.object({ date: z.iso.date().nullable() }))
    if (body.date) dateDeCourses(week.menu, body.date)
    await db.query("update semaines set date_courses = $1 where id = $2", [body.date, week.id])
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })

  // une semaine importée sans quantités n'a pas de cuisson par article
  const cuissonsDe = (menu: Menu | null, nom: string) => (valide(menu) ? cuissonsDesArticles(menu, data.catalog, data.reference).get(nom) : undefined)

  // décoché : il n'avait pas été acheté, aucun plat ne l'a donc pris
  const oublierConsomme = async (semaineId: string, menu: Menu | null, nom: string) => {
    if (!menu?.consommes) return
    const reste = consommesDe(menu, data.catalog, (x) => x !== nom).consommes ?? {}
    await db.query("update semaines set menu = jsonb_set(menu, '{consommes}', $1::text::jsonb) where id = $2 and menu->'consommes' = $3::text::jsonb", [JSON.stringify(reste), semaineId, JSON.stringify(menu.consommes)])
  }

  const cocher = (semaineId: string, nom: string, par: string, b: z.infer<typeof Coche>) =>
    db.query<{ nom: string; achat: string | null; coche: boolean; acheter: boolean; peremption: string | null }>(
      `insert into courses_cochees (semaine_id, nom, achat, par, coche, acheter, peremption) values ($1, $2, $3, $4, $5, coalesce($6::boolean, false), case when $5 then $7::date end)
       on conflict (semaine_id, nom) do update set achat = excluded.achat, par = excluded.par, coche = excluded.coche, acheter = coalesce($6::boolean, courses_cochees.acheter), le = now(),
         peremption = case when not excluded.coche then null when $8 then excluded.peremption else courses_cochees.peremption end
       returning nom, achat, coche, acheter, peremption::text as peremption`,
      [semaineId, nom, b.achat ?? null, par, b.coche, b.acheter ?? null, b.peremption ?? null, b.peremption !== undefined],
    )

  // Une case de la liste, partagée par le foyer ; achat : la quantité affichée au moment de cocher ; acheter : une ligne du placard mise sur la liste
  app.put("/semaines/:semaine/courses/:nom", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const nom = text.safeParse(c.req.param("nom"))
    if (!nom.success) throw new HttpError(400, [http.nomTexte()])
    const body = await parse(c.req, Coche)
    if (body.peremption) plausible(body.peremption)
    const [row] = await cocher(week.id, nom.data, m.id, body)
    if (!body.coche) await oublierConsomme(week.id, week.menu, nom.data)
    await db.query("delete from courses_cochees where semaine_id = $1 and nom = $2 and not coche and not acheter", [week.id, nom.data])
    return c.json({ ...row, ...peremptionDe(row.peremption, cuissonsDe(week.menu, nom.data), week.date_courses), par: m.nom })
  })

  app.post("/semaines/:semaine/courses/ajouts", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    // id : choisi par le téléphone, qui renvoie l'article quand la réponse s'est perdue ; le même id ne l'ajoute qu'une fois
    const body = await parse(c.req, z.object({ nom: text, id: z.uuid().optional() }))
    const [row] = await db.query<{ id: string; nom: string; coche: boolean }>(
      `insert into courses_ajouts (id, semaine_id, nom, par) values ($1, $2, $3, $4)
       on conflict (id) do update set nom = courses_ajouts.nom where courses_ajouts.semaine_id = excluded.semaine_id returning id, nom, coche`,
      [body.id ?? randomUUID(), week.id, body.nom, m.id],
    )
    if (!row) throw new HttpError(404, [http.article()])
    return c.json({ ...row, par: m.nom, rayon: rayonAjout(row.nom, data.catalog) }, 201)
  })

  const ajoutId = (id: string) => {
    if (!z.uuid().safeParse(id).success) throw new HttpError(404, [http.article()])
    return id
  }

  app.patch("/semaines/:semaine/courses/ajouts/:id", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const body = await parse(c.req, z.object({ coche: z.boolean() }))
    const [row] = await db.query<{ id: string; nom: string; par: string | null; coche: boolean }>(
      "update courses_ajouts a set coche = $1 where id = $2 and semaine_id = $3 returning id, nom, (select nom from membres where id = a.par) as par, coche",
      [body.coche, ajoutId(c.req.param("id")), week.id],
    )
    if (!row) throw new HttpError(404, [http.article()])
    return c.json({ ...row, rayon: rayonAjout(row.nom, data.catalog) })
  })

  app.delete("/semaines/:semaine/courses/ajouts/:id", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const [row] = await db.query("delete from courses_ajouts where id = $1 and semaine_id = $2 returning id", [ajoutId(c.req.param("id")), week.id])
    if (!row) throw new HttpError(404, [http.article()])
    return c.body(null, 204)
  })
}

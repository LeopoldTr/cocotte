import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { rayonAjout } from "../bc/ajouts.ts"
import { repasDesArticles } from "../bc/peremption.ts"
import { menuErrors } from "../bc/schema.ts"
import { peremptionDe } from "../bc/semaine.ts"
import { HttpError, parse } from "./http.ts"
import type { Env } from "./http.ts"
import type { Menu } from "../bc/types.ts"
import { text } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// peremption : la date lue sur l'emballage, gardée tant que la case reste cochée ; absente, celle déjà notée reste
const Coche = z.object({ coche: z.boolean(), achat: text.optional(), acheter: z.boolean().optional(), peremption: z.iso.date().nullable().optional() })

// La dépense réelle et la liste de courses partagée
export function routesCourses(app: Hono<Env>, { db, data, weekParam, weekView, weekResponse, semaineDuMembre }: Semaines) {
  app.put("/semaines/:semaine/depense", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const body = await parse(c.req, z.object({ montant: z.number().positive() }))
    await db.query("update semaines set depense_reelle = $1 where id = $2", [body.montant, week.id])
    return c.json({ depense_reelle: body.montant })
  })

  // Le jour prévu des courses, dont dépend ce qui peut s'acheter d'avance ; null revient au jour même
  app.put("/semaines/:semaine/date-courses", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const body = await parse(c.req, z.object({ date: z.iso.date().nullable() }))
    await db.query("update semaines set date_courses = $1 where id = $2", [body.date, week.id])
    return c.json(await weekResponse(m, await weekView(m, week.semaine), c.get("langue")))
  })

  // une semaine importée sans quantités n'a pas de repas par article
  const repasDe = (menu: Menu | null, nom: string) => (menu && !menuErrors(menu).length ? repasDesArticles(menu, data.catalog).get(nom) : undefined)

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
    const [row] = await cocher(week.id, nom.data, m.id, await parse(c.req, Coche))
    await db.query("delete from courses_cochees where semaine_id = $1 and nom = $2 and not coche and not acheter", [week.id, nom.data])
    return c.json({ ...row, ...peremptionDe(row.peremption, repasDe(week.menu, nom.data)), par: m.nom })
  })

  app.post("/semaines/:semaine/courses/ajouts", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const body = await parse(c.req, z.object({ nom: text }))
    const [row] = await db.query<{ id: string; nom: string; coche: boolean }>("insert into courses_ajouts (semaine_id, nom, par) values ($1, $2, $3) returning id, nom, coche", [week.id, body.nom, m.id])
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

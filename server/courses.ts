import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { rayonAjout } from "../bc/ajouts.ts"
import { HttpError, parse } from "./http.ts"
import type { Env } from "./http.ts"
import { text } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// La dépense réelle et la liste de courses partagée
export function routesCourses(app: Hono<Env>, { db, data, weekParam, weekView, semaineDuMembre }: Semaines) {
  app.put("/semaines/:semaine/depense", async (c) => {
    const week = await weekView(c.get("membre"), weekParam(c.req.param("semaine")))
    const body = await parse(c.req, z.object({ montant: z.number().positive() }))
    await db.query("update semaines set depense_reelle = $1 where id = $2", [body.montant, week.id])
    return c.json({ depense_reelle: body.montant })
  })

  // Une case de la liste, partagée par le foyer ; achat : la quantité affichée au moment de cocher ; acheter : une ligne du placard mise sur la liste
  app.put("/semaines/:semaine/courses/:nom", async (c) => {
    const { m, week } = await semaineDuMembre(c)
    const nom = text.safeParse(c.req.param("nom"))
    if (!nom.success) throw new HttpError(400, [http.nomTexte()])
    const body = await parse(c.req, z.object({ coche: z.boolean(), achat: text.optional(), acheter: z.boolean().optional() }))
    const [row] = await db.query<{ nom: string; achat: string | null; coche: boolean; acheter: boolean }>(
      `insert into courses_cochees (semaine_id, nom, achat, par, coche, acheter) values ($1, $2, $3, $4, $5, coalesce($6::boolean, false))
       on conflict (semaine_id, nom) do update set achat = excluded.achat, par = excluded.par, coche = excluded.coche, acheter = coalesce($6::boolean, courses_cochees.acheter), le = now()
       returning nom, achat, coche, acheter`,
      [week.id, nom.data, body.achat ?? null, m.id, body.coche, body.acheter ?? null],
    )
    await db.query("delete from courses_cochees where semaine_id = $1 and nom = $2 and not coche and not acheter", [week.id, nom.data])
    return c.json({ ...row, par: m.nom })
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

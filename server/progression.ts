import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { bilanMois, semainesDuMois } from "../bc/progression.ts"
import type { Menu } from "../bc/types.ts"
import { HttpError } from "./http.ts"
import type { Env } from "./http.ts"
import type { Semaines } from "./semaines.ts"

const MOIS = /^\d{4}-(0[1-9]|1[0-2])$/
const moisDe = (d: Date) => new Intl.DateTimeFormat("fr-CA", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit" }).format(d)

// L'objectif du mois : chaque semaine tient dans son budget
export function routesProgression(app: Hono<Env>, { db, now }: Semaines) {
  app.get("/progression", async (c) => {
    const mois = c.req.query("mois") ?? moisDe(now())
    if (!MOIS.test(mois)) throw new HttpError(400, [http.moisFormat()])
    const m = c.get("membre")
    const semaines = await db.query<{ semaine: string; menu: Menu | null; budget: number; depense_reelle: number | null }>(
      "select semaine, menu, coalesce(nullif((menu->'params'->>'budget')::float8, 0), budget) as budget, depense_reelle from semaines where foyer_id = $1 and semaine = any($2)",
      [m.foyer_id, semainesDuMois(mois)],
    )
    return c.json(bilanMois(mois, semaines))
  })
}

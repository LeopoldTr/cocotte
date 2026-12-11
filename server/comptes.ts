import { http } from "../bc/messages/http.ts"
import type { Hono } from "hono"
import { z } from "zod"
import type { Foyers } from "./contexte.ts"
import type { Db } from "./db.ts"
import { creerFoyer } from "./foyers.ts"
import { hash, HttpError, newJeton, parse } from "./http.ts"
import type { Env } from "./http.ts"
import { text } from "./schemas.ts"

// Relie deux fiches de foyers différents à une même personne ; deux comptes déjà formés n'en font plus qu'un.
export async function relier(db: Db, a: string, b: string) {
  const fiches = await db.query<{ foyer_id: string }>("select foyer_id from membres where id in ($1, $2)", [a, b])
  if (fiches.length !== 2 || fiches[0].foyer_id === fiches[1].foyer_id) throw new Error("deux fiches de foyers différents attendues")
  const [{ compte }] = await db.query<{ compte: string }>(
    `update membres set compte = (select coalesce(min(compte::text)::uuid, gen_random_uuid()) from membres where id in ($1, $2))
     where id in ($1, $2) or compte in (select compte from membres where id in ($1, $2)) returning compte`,
    [a, b],
  )
  return compte
}

// le compte de la fiche, créé à la première demande
const compteDe = async (db: Db, membre: string) =>
  (await db.query<{ compte: string }>("update membres set compte = coalesce(compte, gen_random_uuid()) where id = $1 returning compte", [membre]))[0].compte

// Les autres foyers de la personne : la liste, un jeton pour ce téléphone dans l'un d'eux, un foyer de plus
export function routesComptes(app: Hono<Env>, foyers: Foyers) {
  const { db } = foyers

  app.get("/moi/espaces", async (c) => {
    const espaces = await db.query<{ id: string; nom: string; code: string }>(
      `select f.id, f.nom, f.code from membres moi join membres a on a.compte = moi.compte and a.id <> moi.id
       join foyers f on f.id = a.foyer_id where moi.id = $1 order by f.cree_le`,
      [c.get("membre").id],
    )
    return c.json({ espaces })
  })

  // le téléphone qui le demande prend la fiche de la personne dans ce foyer : son ancien téléphone y est déconnecté
  app.post("/moi/espaces/:foyer", async (c) => {
    const id = c.req.param("foyer")
    const jeton = newJeton()
    const [membre] = z.uuid().safeParse(id).success
      ? await db.query<{ id: string; nom: string }>(
          "update membres a set jeton_hash = $1 from membres moi where moi.id = $2 and a.compte = moi.compte and a.id <> moi.id and a.foyer_id = $3 returning a.id, a.nom",
          [hash(jeton), c.get("membre").id, id],
        )
      : []
    if (!membre) throw new HttpError(404, [http.foyer()])
    const [foyer] = await db.query("select id, nom, code from foyers where id = $1", [id])
    return c.json({ foyer, membre, jeton })
  })

  // un foyer créé depuis l'app est rattaché à la personne qui le crée ; sans prénom, le sien
  app.post("/moi/espaces", async (c) => {
    const m = c.get("membre")
    const body = await parse(c.req, z.object({ nom: text.optional(), membre: text.optional() }))
    return c.json(await creerFoyer(foyers, body.membre ?? m.nom, body.nom, await compteDe(db, m.id)), 201)
  })
}

import { http } from "../bc/messages/http.ts"
import { existsSync, readFileSync } from "node:fs"
import type { Hono } from "hono"
import { referentiel } from "../bc/referentiel.ts"
import type { Dependances } from "./contexte.ts"
import { HttpError } from "./http.ts"
import type { Env } from "./http.ts"

// Santé, référentiel, APK publié, icônes et illustrations : sans jeton
export function routesStatiques(app: Hono<Env>, { db, icons, releases }: Dependances) {
  app.get("/sante", (c) => c.json({ ok: true }))

  // les vocabulaires de l'app (équipements, régimes, allergènes, pays, rayons…) : gardés en cache hors ligne
  app.get("/reference", (c) => c.json(referentiel()))

  // Dernier APK publié par la CI : l'app compare son numéro de build et propose la mise à jour.
  app.get("/app/version", (c) => {
    const path = releases && `${releases}/version.json`
    if (!path || !existsSync(path)) throw new HttpError(404, [http.versionPubliee()])
    return c.json(JSON.parse(readFileSync(path, "utf8")))
  })

  app.get("/app/batch-cooking.apk", (c) => {
    const path = releases && `${releases}/batch-cooking.apk`
    if (!path || !existsSync(path)) throw new HttpError(404, [http.versionPubliee()])
    return c.body(readFileSync(path), 200, { "content-type": "application/vnd.android.package-archive", "content-disposition": 'attachment; filename="batch-cooking.apk"' })
  })

  // liens exigés par la fiche Play Store
  for (const page of ["confidentialite", "suppression"])
    app.get(`/${page}`, (c) => c.html(readFileSync(new URL(`pages/${page}.html`, import.meta.url), "utf8")))

  app.get("/icones/:fichier", (c) => {
    const f = c.req.param("fichier")
    const path = icons && /^[a-z0-9-]+\.webp$/.test(f) ? `${icons}/${f}` : undefined
    if (!path || !existsSync(path)) throw new HttpError(404, [http.icone()])
    return c.body(readFileSync(path), 200, { "content-type": "image/webp", "cache-control": "public, max-age=604800" })
  })

  // peinte à la création de la recette (ou rattrapée au démarrage) : absente, l'app garde son repli
  app.get("/illustrations/:fichier", async (c) => {
    const id = UUID.exec(c.req.param("fichier"))?.[1]
    const [r] = id ? await db.query<{ image: Uint8Array }>("select image from illustrations where recette_id = $1", [id]) : []
    if (!r) throw new HttpError(404, [http.illustration()])
    return c.body(new Uint8Array(r.image), 200, { "content-type": "image/webp", "cache-control": "public, max-age=604800" })
  })
}

const UUID = /^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\.webp$/

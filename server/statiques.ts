import { http } from "../bc/messages/http.ts"
import { existsSync, readFileSync } from "node:fs"
import type { Context, Hono } from "hono"
import { referentiel } from "../bc/referentiel.ts"
import type { Dependances } from "./contexte.ts"
import { HttpError } from "./http.ts"
import type { Env } from "./http.ts"

// Santé, référentiel, APK publié, icônes, illustrations et photos : sans jeton
export function routesStatiques(app: Hono<Env>, { db, icons, releases }: Dependances) {
  // le processus répond : le HEALTHCHECK de l'image s'y fie, et Traefik retire un conteneur `unhealthy`. Sans la base,
  // sinon sa panne donnerait un 404 sur tout le site
  app.get("/sante", (c) => c.json({ ok: true }))

  // la base répond : attendu par le déploiement et la supervision, 503 sans détail sinon
  app.get("/pret", async (c) => {
    const ok = await baseRepond(db)
    return c.json({ ok }, ok ? 200 : 503)
  })

  // les vocabulaires de l'app (équipements, régimes, allergènes, pays, rayons…) : dans la langue de l'app, gardés en cache hors ligne
  app.get("/reference", (c) => c.json(referentiel(c.get("langue"))))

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

  // l'image d'une recette, en base : absente, l'app garde son repli
  const image = async (c: Context<Env>, colonne: string, id = "00000000-0000-0000-0000-000000000000") => {
    const [r] = await db.query<{ image: Uint8Array }>(`select ${colonne} where recette_id = $1`, [id])
    if (!r) throw new HttpError(404, [http.illustration()])
    return c.body(new Uint8Array(r.image), 200, { "content-type": "image/webp", "cache-control": "public, max-age=604800" })
  }

  // peinte à la gouache, pour les apps d'avant les cocottes
  app.get("/illustrations/:fichier", (c) => image(c, "image from illustrations", ILLUSTRATION.exec(c.req.param("fichier"))?.[1]))

  // la photo générée du plat, <id>.webp pour la fiche ou <id>-petite.webp pour les listes
  app.get("/photos/:fichier", (c) => {
    const [, id, petite] = PHOTO.exec(c.req.param("fichier")) ?? []
    return image(c, petite ? "petite as image from photos" : "grande as image from photos", id)
  })
}

// plus court que le --max-time 5 de deploy.sh : une base muette donne un 503, pas une sonde coupée
const DELAI_BASE = 2000

async function baseRepond(db: Dependances["db"]) {
  let minuteur: NodeJS.Timeout | undefined
  const trop_long = new Promise<never>((_, rejeter) => (minuteur = setTimeout(() => rejeter(new Error("délai dépassé")), DELAI_BASE)))
  try {
    await Promise.race([db.query("select 1"), trop_long])
    return true
  } catch (e) {
    console.error("pret: la base ne répond pas", e)
    return false
  } finally {
    clearTimeout(minuteur)
  }
}

const ILLUSTRATION = /^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\.webp$/
const PHOTO = /^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(-petite)?\.webp$/

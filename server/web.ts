import { http } from "../bc/messages/http.ts"
import { readFileSync, statSync } from "node:fs"
import { extname, join, normalize } from "node:path"
import type { Hono } from "hono"
import type { Dependances } from "./contexte.ts"
import { HttpError } from "./http.ts"
import type { Env } from "./http.ts"

const TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".json": "application/json",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
}

// Le fichier du build web demandé, jamais hors de son dossier ; undefined s'il n'existe pas.
function fichierWeb(racine: string | undefined, demande: string) {
  // un octet nul fait lever statSync : un tel nom n'existe jamais
  if (!racine || demande.includes("\0")) return undefined
  // Hono a déjà décodé le chemin : le redécoder ferait planter un « % » isolé
  const path = join(racine, normalize(`/${demande}`))
  const infos = statSync(path, { throwIfNoEntry: false })
  return infos?.isFile() ? { path, infos } : undefined
}

const typeDe = (path: string) => TYPES[extname(path)] ?? "application/octet-stream"

// Comparaison faible d'If-None-Match (RFC 9110 §13.1.2) : compress() renvoie l'ETag affaibli (W/"…") dès qu'il compresse.
const dejaEnCache = (ifNoneMatch: string | undefined, etag: string) =>
  ifNoneMatch?.split(",").some((v) => v.trim() === "*" || v.trim().replace(/^W\//, "") === etag) ?? false

// L'app dans le navigateur, pour qui n'a pas de téléphone Android : le build web publié par la CI à côté de l'APK, sans jeton
export function routesWeb(app: Hono<Env>, { releases }: Dependances) {
  app.get("/web", (c) => c.redirect("/web/", 308))

  const racine = releases && join(releases, "web")
  app.get("/web/*", (c) => {
    const fichier = fichierWeb(racine, c.req.path.slice("/web/".length) || "index.html")
    if (!fichier) throw new HttpError(404, [http.pageWeb()])
    // les fichiers du build gardent leur nom d'une version à l'autre : le navigateur revalide à chaque ouverture, et ne retélécharge que ce qui a changé
    const entetes = { etag: `"${fichier.infos.size}-${Math.floor(fichier.infos.mtimeMs)}"`, "cache-control": "no-cache" }
    if (dejaEnCache(c.req.header("if-none-match"), entetes.etag)) return c.body(null, 304, entetes)
    return c.body(readFileSync(fichier.path), 200, { ...entetes, "content-type": typeDe(fichier.path) })
  })
}

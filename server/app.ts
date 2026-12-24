import { readFileSync } from "node:fs"
import { Hono } from "hono"
import { bodyLimit } from "hono/body-limit"
import { compress } from "hono/compress"
import { http } from "../bc/messages/http.ts"
import { langueDe, rendre } from "../bc/messages.ts"
import type { Catalog, Item } from "../bc/types.ts"
import { routesCatalogue } from "./catalogue.ts"
import { routesComptes } from "./comptes.ts"
import { foyerServices } from "./contexte.ts"
import type { AppData, Options } from "./contexte.ts"
import { routesCourses } from "./courses.ts"
import type { Db } from "./db.ts"
import { routesEnvies } from "./envies.ts"
import { routesFoyers, routesMembres } from "./foyers.ts"
import { decalageDe, HttpError, membreDuTelephone } from "./http.ts"
import type { Env } from "./http.ts"
import { routesMcp } from "./mcp.ts"
import { routesAssistants, routesOAuth } from "./oauth.ts"
import { routesPartage } from "./partage.ts"
import { routesPlan } from "./plan.ts"
import { routesPlatsPlan } from "./plats-plan.ts"
import { routesProgression } from "./progression.ts"
import { routesProposer } from "./proposer.ts"
import { recetteServices, routesRecettes } from "./recettes.ts"
import { routesSemaines, semaineServices } from "./semaines.ts"
import { routesSejours, sejourServices } from "./sejours.ts"
import { routesStatiques } from "./statiques.ts"
import { routesWeb } from "./web.ts"

export function loadData(root: URL): AppData {
  const read = (path: string) => JSON.parse(readFileSync(new URL(path, root), "utf8"))
  return { catalog: read("data/ingredients.json"), reference: read("data/reference.json"), ciqual: read("data/ciqual.json"), co2: read("data/co2.json") }
}

// Ajoute au catalogue vérifié les ingrédients appris à la volée, marqués comme tels : sans annotation, leurs allergènes et leur origine sont inconnus.
export async function loadAdded(db: Db, catalog: Catalog): Promise<void> {
  for (const r of await db.query<{ nom: string; item: Item }>("select nom, item from ingredients")) catalog[r.nom] = { ...r.item, appris: true }
  for (const r of await db.query<{ alias: string; nom: string }>("select alias, nom from ingredient_alias")) {
    const it = catalog[r.nom]
    if (it) it.alias = [...(it.alias ?? []), r.alias]
  }
}

// Les routes sont enregistrées dans cet ordre : tout ce qui suit le contrôle du jeton exige un membre
export function createApp({ db, data, icons, releases, now = () => new Date() }: Options) {
  const app = new Hono<Env>()
  // /recettes pèse plus d'un Mo en clair, ~5 fois moins compressé
  app.use(compress())
  // la langue de la réponse suit l'en-tête Accept-Language ; sans lui, le français
  app.use("*", async (c, next) => {
    c.set("langue", langueDe(c.req.header("accept-language")))
    await next()
  })
  app.use(bodyLimit({ maxSize: 64 * 1024, onError: (c) => c.json({ erreurs: [http.corpsTropVolumineux()[langueDe(c.req.header("accept-language"))]] }, 413) }))
  app.onError((err, c) => {
    const langue = c.get("langue") ?? "fr"
    if (err instanceof HttpError) return c.json({ erreurs: rendre(err.erreurs, langue), ...(err.raison && { raison: err.raison[langue] }) }, err.status)
    console.error(err)
    return c.json({ erreurs: [http.erreurInterne()[langue]] }, 500)
  })
  const deps = { db, data, icons, releases, now }
  const foyers = { ...deps, ...foyerServices(deps) }
  const recettes = { ...foyers, ...recetteServices(foyers) }
  const s = { ...recettes, ...semaineServices(recettes) }
  const sejours = sejourServices(s)

  routesStatiques(app, deps)
  routesWeb(app, deps)
  routesFoyers(app, foyers)
  routesOAuth(app, db)
  // le MCP accepte aussi les jetons d'assistant : il vérifie lui-même
  routesMcp(app, s, sejours)

  // tout ce qui suit exige un jeton de membre
  app.use("*", async (c, next) => {
    const jeton = c.req.header("authorization")?.replace(/^Bearer /, "")
    const membre = jeton && (await membreDuTelephone(db, jeton))
    if (!membre) throw new HttpError(401, [http.jetonInvalide()])
    c.set("membre", { ...membre, decalage: decalageDe(c.req.header("x-decalage")) })
    await next()
  })

  routesMembres(app, foyers)
  routesSejours(app, s, sejours)
  routesComptes(app, foyers)
  routesRecettes(app, recettes)
  routesEnvies(app, db)
  routesCatalogue(app, deps)
  routesPartage(app, s)
  routesSemaines(app, s)
  routesProposer(app, s)
  routesPlan(app, s)
  routesPlatsPlan(app, s)
  routesCourses(app, s)
  routesProgression(app, s)
  routesAssistants(app, db)

  return app
}

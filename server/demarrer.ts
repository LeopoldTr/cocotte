import { serve } from "@hono/node-server"
import { createApp, loadAdded } from "./app.ts"
import type { AppData } from "./contexte.ts"
import { migrate, postgresDb } from "./db.ts"
import { structurerExistantes } from "./etapes.ts"

type Demarrage = { url: string; port: number; data: AppData; icons?: string; releases?: string }

// Base migrée puis serveur ; main.ts et la vérification locale (scripts/verif/api.ts) le lancent
export async function demarrer({ url, port, data, icons = new URL("../icones", import.meta.url).pathname, releases = new URL("../releases", import.meta.url).pathname }: Demarrage) {
  const db = postgresDb(url)
  await migrate(db)
  const structurees = await structurerExistantes(db)
  if (structurees.recettes || structurees.semaines) console.log(`étapes structurées : ${structurees.recettes} recettes, ${structurees.semaines} semaines`)
  await loadAdded(db, data.catalog)
  const app = createApp({ db, data, icons, releases })
  return serve({ fetch: app.fetch, port }, (info) => console.log(`API batch cooking sur le port ${info.port}`))
}

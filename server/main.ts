import { loadData } from "./app.ts"
import { demarrer } from "./demarrer.ts"

const { DATABASE_URL, ICONS_DIR, RELEASES_DIR } = process.env
if (!DATABASE_URL) throw new Error("DATABASE_URL manquant")

await demarrer({
  url: DATABASE_URL,
  port: Number(process.env.PORT ?? 3000),
  data: loadData(new URL("..", import.meta.url)),
  icons: ICONS_DIR ?? new URL("../icones", import.meta.url).pathname,
  releases: RELEASES_DIR,
})

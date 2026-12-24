import { readFileSync } from "node:fs"
import { join } from "node:path"
import { postgresDb } from "../server/db.ts"
import { annuler, importer, type Manifeste } from "../server/photos.ts"

// Administration sans écran : photos.ts importer <dossier> [--essai] pose les photos du dossier (manifeste.json, <id>.webp, <id>-petite.webp),
// photos.ts annuler <lot> retire celles d'un import, copies comprises. Les illustrations d'avant ne bougent pas.
const { DATABASE_URL } = process.env
if (!DATABASE_URL) throw new Error("DATABASE_URL manquant")
const [action, cible, option] = process.argv.slice(2)
if (!["importer", "annuler"].includes(action) || !cible || (option && option !== "--essai")) throw new Error("usage : node scripts/photos.ts importer <dossier> [--essai] | annuler <lot>")
const db = postgresDb(DATABASE_URL)
try {
  if (action === "annuler") console.log(`${await annuler(db, cible)} photos retirées`)
  else {
    const manifeste: Manifeste = JSON.parse(readFileSync(join(cible, "manifeste.json"), "utf8"))
    const bilan = await importer(db, manifeste, (fichier) => readFileSync(join(cible, fichier)), option === "--essai")
    console.log(option === "--essai" ? "essai, rien n'est écrit" : `lot ${manifeste.lot}`, bilan)
  }
} finally {
  await db.close()
}

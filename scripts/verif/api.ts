// L'API de vérification gratuite : le vrai serveur, avec un catalogue partagé semé ; le serveur n'appelle aucun LLM, rien de payant ne peut partir.
import { loadData } from "../../server/app.ts"
import { migrate, postgresDb } from "../../server/db.ts"
import { demarrer } from "../../server/demarrer.ts"
import { semerCatalogue } from "./catalogue-factice.ts"

// RELEASES_DIR : un dossier dont web/ est le build web à servir sous /web/
const { DATABASE_URL, PORT, RELEASES_DIR } = process.env
if (!DATABASE_URL || !PORT) throw new Error("DATABASE_URL et PORT attendus (scripts/verif/launch.sh)")
const data = loadData(new URL("../../", import.meta.url))
const db = postgresDb(DATABASE_URL)
await migrate(db)
await semerCatalogue(db, data)
await db.close()
const serveur = await demarrer({ url: DATABASE_URL, port: Number(PORT), data, releases: RELEASES_DIR })
// Maestro laisse passer 5 s entre deux gestes : la connexion que Node ferme à cet instant ferait échouer l'envoi suivant de l'app
if ("keepAliveTimeout" in serveur) serveur.keepAliveTimeout = 120_000

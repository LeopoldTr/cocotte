import { relier } from "../server/comptes.ts"
import { postgresDb } from "../server/db.ts"

// Administration sans écran : relier-fiches.ts <prénom> liste les fiches de ce prénom, relier-fiches.ts <membre> <membre> les relie à une même personne.
const { DATABASE_URL } = process.env
if (!DATABASE_URL) throw new Error("DATABASE_URL manquant")
const [a, b] = process.argv.slice(2)
if (!a) throw new Error("usage : node scripts/relier-fiches.ts <prénom> | <membre> <membre>")
const db = postgresDb(DATABASE_URL)
try {
  if (b) {
    const compte = await relier(db, a, b)
    console.table(await db.query("select m.id as membre, m.nom, f.nom as foyer from membres m join foyers f on f.id = m.foyer_id where m.compte = $1 order by f.cree_le", [compte]))
  } else {
    console.table(
      await db.query("select m.id as membre, m.nom, f.id as foyer_id, f.nom as foyer, m.jeton_hash is not null as telephone, m.compte from membres m join foyers f on f.id = m.foyer_id where m.nom ilike $1 order by f.cree_le", [a]),
    )
  }
} finally {
  await db.close()
}

// Le catalogue partagé de la vérification gratuite : les recettes factices et leurs variantes, vérifiées par le vrai contrôle
import { loadData } from "../../server/app.ts"
import type { AppData } from "../../server/contexte.ts"
import { postgresDb, type Db } from "../../server/db.ts"
import { ajouterAuCatalogue } from "../../server/partage.ts"
import type { Recette } from "../../server/schemas.ts"
import { IDEES, l, recette } from "./recettes-factices.ts"

// aux arachides, en dernier : la choisir pour Lina (creer-foyer.yaml) bloque la validation (ma-semaine.yaml)
export const AUX_ARACHIDES = recette("Nouilles sautées aux cacahuètes", "Au poulet et au poivron rouge", "thaïlandaise", [l("nouilles de riz", 300), l("blanc de poulet", 400), l("poivron rouge", 300), l("cacahuète", 80), l("huile neutre", 20, "ml")])
const CATALOGUE_FACTICE = [...IDEES, ...IDEES.map((r) => ({ ...r, nom: `${r.nom} du marché` })), AUX_ARACHIDES] as Recette[]

export async function semerCatalogue(db: Db, data: AppData) {
  for (const r of CATALOGUE_FACTICE) await ajouterAuCatalogue(db, data, r, { saisons: [], equipement: [], cle: null })
}

// reset.sh vide toute la base : il ressème le catalogue que l'API a semé à son lancement
if (import.meta.main) {
  const { DATABASE_URL } = process.env
  if (!DATABASE_URL) throw new Error("DATABASE_URL attendu (.verif/etat.env)")
  const db = postgresDb(DATABASE_URL)
  await semerCatalogue(db, loadData(new URL("../../", import.meta.url)))
  await db.close()
}

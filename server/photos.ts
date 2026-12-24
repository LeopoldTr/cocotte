import type { Db } from "./db.ts"
import type { Recette } from "./schemas.ts"

type Ingredients = Pick<Recette, "ingredients">

// La photo montre des ingrédients, pas des doses : elle vaut tant que la liste des noms est la même.
const cle = (r: Ingredients) => JSON.stringify([...new Set(r.ingredients.map((l) => l.nom))].sort())
export const memesIngredients = (a: Ingredients, b: Ingredients) => cle(a) === cle(b)

// ingredients : ceux que la photo montre, tels que la recette les avait quand elle a été faite
export type Manifeste = { lot: string; photos: { id: string; fichier: string; ingredients: string[] }[] }

const estWebp = (b: Uint8Array) => new TextDecoder("latin1").decode(b.subarray(0, 12)).replace(/^RIFF.{4}/s, "") === "WEBP"

type Ligne = { id: string; contenu: Recette; origine_id: string | null; photo: boolean }
const sansEcrire: Db["query"] = async () => []
type Lire = (fichier: string) => Uint8Array

// Une recette supprimée ou aux ingrédients changés depuis est laissée sans photo ; relancer ne repose que ce qui manque.
export async function importer(db: Db, { lot, photos }: Manifeste, lire: Lire, essai = false) {
  const recettes = await db.query<Ligne>("select r.id, r.contenu, r.origine_id, exists (select 1 from photos p where p.recette_id = r.id) as photo from recettes r")
  const connues = new Map(recettes.map((r) => [r.id, r]))
  const enPhoto = new Set(recettes.filter((r) => r.photo).map((r) => r.id))
  const ecrire = essai ? sansEcrire : db.query
  const bilan = { posees: 0, copies: 0, deja: 0, supprimees: 0, changees: 0, octets: 0 }
  for (const p of photos) {
    const etat = etatDe(connues.get(p.id), p.ingredients)
    bilan[etat]++
    if (etat !== "posees") continue
    const [grande, petite] = [lireWebp(lire, `${p.fichier}.webp`), lireWebp(lire, `${p.fichier}-petite.webp`)]
    await ecrire("insert into photos (recette_id, grande, petite, lot) values ($1, $2, $3, $4)", [p.id, grande, petite, lot])
    enPhoto.add(p.id)
    bilan.octets += grande.length + petite.length
  }
  const copies = recettes.filter((r) => !enPhoto.has(r.id) && origineEnPhoto(r, connues, enPhoto))
  bilan.copies = copies.length
  await copierPhotos(ecrire, copies)
  return bilan
}

// une copie faite depuis l'export prend la photo de son origine, comme si elle avait été copiée après
async function copierPhotos(ecrire: Db["query"], copies: Ligne[]) {
  for (const c of copies) await ecrire("insert into photos (recette_id, grande, petite, lot) select $1, grande, petite, lot from photos where recette_id = $2", [c.id, c.origine_id])
}

function origineEnPhoto(copie: Ligne, connues: Map<string, Ligne>, enPhoto: Set<string>) {
  const origine = connues.get(copie.origine_id ?? "")
  return origine !== undefined && enPhoto.has(origine.id) && memesIngredients(copie.contenu, origine.contenu)
}

function etatDe(r: Ligne | undefined, ingredients: string[]) {
  if (!r) return "supprimees"
  if (r.photo) return "deja"
  return memesIngredients(r.contenu, { ingredients: ingredients.map((nom) => ({ nom, qte: 1, unite: "g" })) }) ? "posees" : "changees"
}

function lireWebp(lire: Lire, fichier: string) {
  const image = lire(fichier)
  if (!estWebp(image)) throw new Error(`${fichier} : pas du WebP`)
  return image
}

export async function annuler(db: Db, lot: string) {
  return (await db.query("delete from photos where lot = $1 returning recette_id", [lot])).length
}

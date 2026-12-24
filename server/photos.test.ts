import { test } from "node:test"
import assert from "node:assert/strict"
import { app, auCatalogue, call, newFoyer, rawDb, recette } from "./fixtures.ts"
import { annuler, importer } from "./photos.ts"

const webp = (texte: string) => new TextEncoder().encode(`RIFF0000WEBP${texte}`)
const lire = (fichier: string) => webp(fichier)
const noms = (r: { ingredients: { nom: string }[] }) => r.ingredients.map((l) => l.nom)
const idDuCatalogue = async (nom: string) => (await rawDb.query("select id, contenu from recettes where foyer_id is null and contenu->>'nom' = $1", [nom]))[0]
const compte = async (id: string) => (await rawDb.query("select 1 from photos where recette_id = $1", [id])).length

test("a photo is served in two sizes without a token, announced on the recipe, and leaves with it", async () => {
  const f = await newFoyer("Famille Photo")
  const r = (await call("POST", "/recettes", recette("Dinde photo", "levantine"), f.jeton)).body
  assert.equal(r.photo, false)
  assert.equal((await call("GET", `/photos/${r.id}.webp`)).status, 404)
  await importer(rawDb, { lot: "a", photos: [{ id: r.id, fichier: "001", ingredients: noms(r) }] }, lire)
  for (const [fichier, attendu] of [[`${r.id}.webp`, "001.webp"], [`${r.id}-petite.webp`, "001-petite.webp"]]) {
    const image = await app.request(`/photos/${fichier}`)
    assert.equal(image.headers.get("content-type"), "image/webp")
    assert.equal(await image.text(), `RIFF0000WEBP${attendu}`)
  }
  assert.equal((await call("GET", "/recettes", undefined, f.jeton)).body.find((x: any) => x.id === r.id).photo, true)
  await rawDb.query("delete from recettes where id = $1", [r.id])
  assert.equal(await compte(r.id), 0)
})

test("a household recipe keeps its photo when a dose changes and loses it when an ingredient does", async () => {
  const f = await newFoyer("Famille Dose")
  const base = recette("Dinde dosée", "levantine")
  const r = (await call("POST", "/recettes", base, f.jeton)).body
  await importer(rawDb, { lot: "a", photos: [{ id: r.id, fichier: "002", ingredients: noms(r) }] }, lire)
  const dose = base.ingredients.map((l) => ({ ...l, qte: l.qte + 1 }))
  assert.equal((await call("PUT", `/recettes/${r.id}`, { ...base, ingredients: dose }, f.jeton)).body.photo, true)
  const sansRiz = recette("Dinde dosée", "levantine", { ingredients: base.ingredients.filter((l) => l.nom !== "riz basmati") })
  assert.equal((await call("PUT", `/recettes/${r.id}`, sansRiz, f.jeton)).body.photo, false)
  assert.equal(await compte(r.id), 0)
})

test("a copy of a catalogue recipe takes the photo of its origin, unless its ingredients differ", async () => {
  const base = recette("Dinde du catalogue", "levantine")
  await auCatalogue(base)
  const { id, contenu } = await idDuCatalogue("Dinde du catalogue")
  await importer(rawDb, { lot: "a", photos: [{ id, fichier: "003", ingredients: noms(contenu) }] }, lire)
  const [f, g] = [await newFoyer("Famille Copie"), await newFoyer("Famille Autre")]
  assert.equal((await call("PUT", `/recettes/${id}`, { ...base, portions: 6 }, f.jeton)).body.photo, true)
  const autre = recette("Dinde du catalogue", "levantine", { ingredients: base.ingredients.slice(0, 3) })
  assert.equal((await call("PUT", `/recettes/${id}`, autre, g.jeton)).body.photo, false)
  assert.equal(await compte(id), 1)
})

test("the import skips deleted and changed recipes, serves copies made since, can be rehearsed, rerun and undone", async () => {
  const base = recette("Dinde importée", "levantine")
  await auCatalogue(base)
  const { id, contenu } = await idDuCatalogue("Dinde importée")
  const f = await newFoyer("Famille Import")
  const copie = (await call("PUT", `/recettes/${id}`, { ...base, portions: 6 }, f.jeton)).body.id
  const changee = (await call("POST", "/recettes", recette("Dinde changée", "levantine"), f.jeton)).body.id
  const manifeste = {
    lot: "b",
    photos: [
      { id, fichier: "004", ingredients: noms(contenu) },
      { id: changee, fichier: "005", ingredients: ["carotte"] },
      { id: "00000000-0000-0000-0000-000000000000", fichier: "006", ingredients: [] },
    ],
  }
  const { octets, ...essai } = await importer(rawDb, manifeste, lire, true)
  assert.deepEqual(essai, { posees: 1, copies: 1, deja: 0, supprimees: 1, changees: 1 })
  assert.ok(octets > 0)
  assert.equal(await compte(id), 0)
  await importer(rawDb, manifeste, lire)
  assert.deepEqual([await compte(id), await compte(copie), await compte(changee)], [1, 1, 0])
  const encore = await importer(rawDb, manifeste, lire)
  assert.deepEqual([encore.posees, encore.copies, encore.deja], [0, 0, 1])
  assert.equal(await annuler(rawDb, "b"), 2)
  assert.deepEqual([await compte(id), await compte(copie)], [0, 0])
  await assert.rejects(importer(rawDb, manifeste, () => new TextEncoder().encode("<html>")), /pas du WebP/)
})

test("a recipe edited while the import runs gets no photo of its old ingredients", async () => {
  const f = await newFoyer("Famille Course")
  const base = recette("Dinde en course", "levantine")
  const r = (await call("POST", "/recettes", base, f.jeton)).body
  let modification: Promise<unknown> | undefined
  const lirePendantUneModification = (fichier: string) => {
    modification ??= rawDb.query("update recettes set contenu = jsonb_set(contenu, '{ingredients,0,nom}', '\"tofu\"') where id = $1", [r.id])
    return webp(fichier)
  }
  await importer(rawDb, { lot: "c", photos: [{ id: r.id, fichier: "007", ingredients: noms(r) }] }, lirePendantUneModification)
  await modification
  assert.equal(await compte(r.id), 0)
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { auCatalogue, call, newFoyer, rawDb, recette } from "./fixtures.ts"

// une recette de l'ancien déroulé commun : son étape cuit pour plusieurs plats
const ancienne = recette("Dinde de l'ancien déroulé", "persane", { etapes: [{ texte: "Cuire 1 kg de filet de dinde : 520 g pour ce plat, le reste pour le suivant.", min: 30 }] })

test("without the shared catalogue, the week is not proposed from the household's old recipes", async () => {
  const f = await newFoyer()
  await call("POST", "/recettes", recette("Maison", "levantine"), f.jeton)
  const r = await call("POST", "/semaines/2026-W45/proposer", {}, f.jeton)
  assert.equal(r.status, 503)
  assert.match(r.body.erreurs[0], /catalogue de recettes n'est pas encore chargé/)
})

test("a recipe whose steps serve other dishes is refused on save and never proposed, even liked", async () => {
  for (const [i, c] of ["levantine", "turque", "grecque", "marocaine", "indienne", "coréenne", "mexicaine"].entries()) await auCatalogue(recette(`Catalogue ${i}`, c))
  const f = await newFoyer("Famille Ancienne")
  const refus = await call("POST", "/recettes", ancienne, f.jeton)
  assert.equal(refus.status, 422)
  assert.match(refus.body.erreurs[0], /^etapes\.0 : 1 kg de filet de dinde alors que la recette n'en apporte que 520 g/)

  // déjà en base d'avant le contrôle, et aimée : elle reste hors de la semaine proposée
  const [{ foyer_id }] = await rawDb.query("select foyer_id from membres where foyer_id = (select id from foyers where nom = 'Famille Ancienne')")
  const [{ id }] = await rawDb.query("insert into recettes (foyer_id, contenu) values ($1, $2::text::jsonb) returning id", [foyer_id, JSON.stringify(ancienne)])
  assert.equal((await call("PUT", `/recettes/${id}/avis`, { avis: "aime" }, f.jeton)).status, 200)
  const r = await call("POST", "/semaines/2026-W45/proposer", {}, f.jeton)
  assert.equal(r.status, 200)
  assert.ok(r.body.propositions.length > 0)
  assert.ok(!r.body.propositions.some((p: any) => p.recette.id === id))
})

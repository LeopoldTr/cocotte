import { test } from "node:test"
import assert from "node:assert/strict"
import { call, newFoyer, recette } from "./fixtures.ts"

test("recipes are validated against the catalog and come with cost and nutrition", async () => {
  const f = await newFoyer()
  const bad = await call("POST", "/recettes", recette("X", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }] }), f.jeton)
  assert.equal(bad.status, 422)
  assert.match(bad.body.erreurs[0], /sriracha/)
  const r = await call("POST", "/recettes", recette("Dinde tomate", "levantine"), f.jeton)
  assert.equal(r.status, 201)
  assert.equal(r.body.ingredients[2].nom, "tomate")
  assert.ok(r.body.cout_portion > 0)
  assert.ok(r.body.nutrition.kcal > 300)
  assert.deepEqual(r.body.sans_ciqual, [])
  assert.ok(Array.isArray(r.body.alertes_nutrition))
  // la fiche montre le sel au-dessus du repère, calculé comme dans le rapport de la semaine
  const salee = await call("POST", "/recettes", recette("Dinde salée", "levantine", { ingredients: [...recette("", "").ingredients, { nom: "sel", qte: 40, unite: "g" }] }), (await newFoyer()).jeton)
  assert.ok(salee.body.alertes_nutrition.some((a: { code: string; bloquante: boolean; texte: string }) => a.code === "nutrition" && !a.bloquante && /^Dinde salée : sel \d+,\d g \(max [\d,.]+\) par portion$/.test(a.texte)), JSON.stringify(salee.body.alertes_nutrition))
  assert.deepEqual(r.body.etiquettes, { vegetarien: false, vegetalien: false, sans_porc: true, allergenes: [], piquant: false, inconnus: [] })
  const list = await call("GET", "/recettes", undefined, f.jeton)
  assert.deepEqual(list.body.map((x: any) => x.nom), ["Dinde tomate"])
  const other = await newFoyer("Autres", "Zoé")
  assert.equal((await call("GET", "/recettes", undefined, other.jeton)).body.length, 0)
  assert.equal((await call("PUT", `/recettes/${r.body.id}`, recette("Volée", "turque"), other.jeton)).status, 404)
  const upd = await call("PUT", `/recettes/${r.body.id}`, recette("Dinde tomate épicée", "levantine", { description: "Riz basmati et tomates (du jardin)" }), f.jeton)
  assert.equal(upd.body.nom, "Dinde tomate épicée")
  assert.equal(upd.body.description, "Riz basmati et tomates (du jardin)")
  assert.equal(r.body.description, "")
})

test("a household keeps its notes and real spending", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Seule", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W42/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.equal((await call("PUT", "/semaines/2026-W42/depense", { montant: 27.4 }, f.jeton)).body.depense_reelle, 27.4)
  assert.equal((await call("PUT", `/recettes/${r.id}/note`, { semaine: "2026-W42", note: "top", retour: "super" }, f.jeton)).status, 200)
  assert.equal((await call("GET", "/recettes", undefined, f.jeton)).body[0].notes[0].note, "top")
})

test("a household keeps an undated memo on a recipe, separate from weekly notes", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Seule", "levantine"), f.jeton)).body
  assert.equal(r.memo, "")
  const maj = await call("PUT", `/recettes/${r.id}/memo`, { memo: "moins de sel" }, f.jeton)
  assert.equal(maj.status, 200)
  assert.equal(maj.body.memo, "moins de sel")
  assert.equal((await call("GET", "/recettes", undefined, f.jeton)).body[0].memo, "moins de sel")
  const other = await newFoyer("Autres", "Zoé")
  assert.equal((await call("PUT", `/recettes/${r.id}/memo`, { memo: "volé" }, other.jeton)).status, 404)
})

test("a member hearts any recipe from its card, outside any week", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Repérée", "levantine"), f.jeton)).body
  assert.deepEqual(r.avis, [])
  assert.equal((await call("PUT", `/recettes/${r.id}/avis`, { avis: "aime" }, f.jeton)).status, 200)
  assert.deepEqual((await call("GET", "/recettes", undefined, f.jeton)).body[0].avis, [{ membre: "Alex", avis: "aime" }])
  assert.equal((await call("PUT", `/recettes/${r.id}/avis`, { avis: "adore" }, f.jeton)).status, 400)
  assert.equal((await call("PUT", `/recettes/${r.id}/avis`, { avis: "aime" }, (await newFoyer("Autres", "Zoé")).jeton)).status, 404)
  assert.equal((await call("DELETE", `/recettes/${r.id}/avis`, undefined, f.jeton)).status, 204)
  assert.deepEqual((await call("GET", "/recettes", undefined, f.jeton)).body[0].avis, [])
})

test("editing a recipe of the validated week says so, and revalidating replans it", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Validée", "levantine"), f.jeton)).body
  const autre = (await call("POST", "/recettes", recette("Hors menu", "turque"), f.jeton)).body
  assert.equal((await call("PUT", `/recettes/${r.id}`, recette("Validée", "levantine"), f.jeton)).body.dans_semaine, false)
  await call("PUT", `/semaines/2026-W37/recettes/${r.id}`, { portions: 10 }, f.jeton)
  await call("POST", "/semaines/2026-W37/plan", {}, f.jeton)
  const upd = await call("PUT", `/recettes/${r.id}`, recette("Validée", "levantine", { etapes: [{ texte: "Cuire autrement : dinde, riz basmati, tomates, huile", min: 40 }] }), f.jeton)
  assert.deepEqual([upd.status, upd.body.dans_semaine], [200, true])
  assert.equal((await call("PUT", `/recettes/${autre.id}`, recette("Hors menu", "turque"), f.jeton)).body.dans_semaine, false)
  const replan = (await call("POST", "/semaines/2026-W37/plan", {}, f.jeton)).body
  assert.deepEqual([replan.inchange, replan.menu.session[0].texte], [false, "Cuire autrement : dinde, riz basmati, tomates, huile"])
  assert.equal((await call("POST", "/semaines/2026-W37/plan", {}, f.jeton)).body.inchange, true)
})

test("a recipe is already cooked once it was on the validated menu of a past or current week", async () => {
  const f = await newFoyer()
  const ids: Record<string, string> = {}
  for (const nom of ["Passée", "Courante", "Future", "Choisie", "Jamais"]) ids[nom] = (await call("POST", "/recettes", recette(nom, "levantine"), f.jeton)).body.id
  for (const [semaine, nom] of [["2026-W30", "Passée"], ["2026-W36", "Courante"], ["2026-W37", "Future"]]) {
    await call("PUT", `/semaines/${semaine}/recettes/${ids[nom]}`, { portions: 10 }, f.jeton)
    assert.equal((await call("POST", `/semaines/${semaine}/plan`, {}, f.jeton)).status, 200)
  }
  await call("PUT", `/semaines/2026-W35/recettes/${ids.Choisie}`, { portions: 10 }, f.jeton)
  const list = (await call("GET", "/recettes", undefined, f.jeton)).body
  assert.deepEqual(Object.fromEntries(list.map((r: any) => [r.nom, r.deja_cuisinee])), { Passée: true, Courante: true, Future: false, Choisie: false, Jamais: false })
  const other = await newFoyer("Autres", "Zoé")
  await call("POST", "/recettes", recette("Passée", "levantine"), other.jeton)
  assert.equal((await call("GET", "/recettes", undefined, other.jeton)).body[0].deja_cuisinee, false)
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { VERSION, vocabulaire } from "./envies.ts"
import { auCatalogue, call, newFoyer, rawDb, recette, repas } from "./fixtures.ts"

const cuisines = ["levantine", "turque", "grecque", "marocaine", "persane", "indienne", "coréenne", "mexicaine"]

test("a full week is proposed without any LLM, favourites first, within the budget", async () => {
  for (const [i, c] of cuisines.entries()) await auCatalogue(recette(`Catalogue ${i}`, c))
  const f = await newFoyer()
  const favori = (await call("POST", "/recettes", recette("Favori maison", "levantine"), f.jeton)).body
  await call("PUT", `/recettes/${favori.id}/avis`, { avis: "aime" }, f.jeton)
  const passee = (await call("GET", "/recettes", undefined, f.jeton)).body.find((r: any) => r.nom === "Catalogue 1")
  await call("PUT", `/recettes/${passee.id}/avis`, { avis: "passe" }, f.jeton)
  const r = await call("POST", "/semaines/2026-W45/proposer", {}, f.jeton)
  assert.equal(r.status, 200)
  const choisies = r.body.propositions.filter((p: any) => p.portions > 0)
  assert.ok(choisies.some((p: any) => p.recette.id === favori.id))
  assert.equal(choisies.length, Math.ceil(r.body.objectif / 5))
  assert.ok(!choisies.some((p: any) => p.recette.id === passee.id))
  assert.equal(new Set(choisies.map((p: any) => p.recette.cuisine)).size, choisies.length)
  assert.equal(r.body.portions, r.body.objectif)
  assert.deepEqual([r.body.apercu.erreurs, r.body.apercu.couverts.manquants], [[], []])
  assert.ok(r.body.apercu.cout <= r.body.budget)
  assert.equal(r.body.generation_statut, null)

  // remplacer un plat : des alternatives hors sélection, puis l'échange à portions égales
  const cible = choisies[1]
  const alternatives = (await call("GET", `/semaines/2026-W45/remplacer/${cible.recette.id}`, undefined, f.jeton)).body
  assert.ok(alternatives.length >= 2 && alternatives.length <= 3)
  assert.ok(alternatives.every((a: any) => !choisies.some((p: any) => p.recette.id === a.id)))
  const apres = (await call("POST", `/semaines/2026-W45/remplacer/${cible.recette.id}`, { par: alternatives[0].id }, f.jeton)).body
  const nouvelles = apres.propositions.filter((p: any) => p.portions > 0)
  assert.ok(!nouvelles.some((p: any) => p.recette.id === cible.recette.id))
  assert.equal(nouvelles.find((p: any) => p.recette.id === alternatives[0].id).portions, cible.portions)
  assert.equal(apres.portions, r.body.portions)
  assert.equal((await call("GET", `/semaines/2026-W45/remplacer/${cible.recette.id}`, undefined, f.jeton)).status, 404)
})

test("every liked recipe never cooked yet is in the proposed week, even two of the same cuisine", async () => {
  const f = await newFoyer()
  const catalogue = (await call("GET", "/recettes", undefined, f.jeton)).body.filter((r: any) => r.catalogue)
  const turque = (await auCatalogue(recette("Catalogue turc bis", "turque", { ingredients: [{ nom: "pois chiches", qte: 400, unite: "g" }, { nom: "aubergine", qte: 500, unite: "g" }, { nom: "oignon jaune", qte: 150, unite: "g" }, { nom: "huile d'olive", qte: 2, unite: "cs" }] })))
  assert.equal(turque.statut, "verifiee")
  const aimees = [catalogue.find((r: any) => r.cuisine === "turque").id, turque.id]
  for (const id of aimees) await call("PUT", `/recettes/${id}/avis`, { avis: "aime" }, f.jeton)
  const choisies = (await call("POST", "/semaines/2026-W44/proposer", {}, f.jeton)).body.propositions.filter((p: any) => p.portions > 0).map((p: any) => p.recette.id)
  assert.deepEqual(aimees.filter((id) => !choisies.includes(id)), [])
})

test("nothing fits the budget: the proposal says to ask the assistant for ideas", async () => {
  const f = await newFoyer()
  await call("PUT", "/foyer/reglages", { budget_max: 1 }, f.jeton)
  const r = await call("POST", "/semaines/2026-W46/proposer", {}, f.jeton)
  assert.equal(r.status, 422)
  assert.match(r.body.erreurs[0], /le budget de 1,00 € est trop bas.*demande des idées à ton assistant/)
  // la raison seule, pour la phrase de l'app
  assert.match(r.body.raison, /^le budget de 1,00 € est trop bas/)
})

test("a craving picked in one touch puts the recipes ranked highest on it first, in the proposal and in the replacements", async () => {
  const f = await newFoyer()
  // d'autres ingrédients que les recettes des autres tests : sinon le contrôle de doublon la garde en brouillon
  const ingredients = [
    { nom: "lentilles vertes", qte: 400, unite: "g" },
    { nom: "carotte", qte: 500, unite: "g" },
    { nom: "oignon jaune", qte: 150, unite: "g" },
    { nom: "huile d'olive", qte: 2, unite: "cs" },
  ]
  const reconfort = await auCatalogue(recette("Lentilles mijotées réconfortantes", "française", { ingredients }))
  assert.equal(reconfort.statut, "verifiee")
  const visibles = (await call("GET", "/recettes", undefined, f.jeton)).body
  const scores = (id: string) => Object.fromEntries(vocabulaire.map((v) => [v.id, v.id === "reconfortant" && id === reconfort.id ? 0.95 : 0.1]))
  for (const r of visibles) await rawDb.query("insert into envies (recette_id, version, scores) values ($1, $2, $3::text::jsonb) on conflict do nothing", [r.id, VERSION, JSON.stringify(scores(r.id))])

  const semaine = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.deepEqual(semaine.envies.map((e: any) => e.id).slice(0, 2), ["reconfortant", "gourmand"])
  assert.equal(semaine.envies[0].libelle, "Réconfortant")

  const avec = (await call("POST", "/semaines/2026-W47/proposer", { envie: "reconfortant" }, f.jeton)).body
  const choisies = avec.propositions.filter((p: any) => p.portions > 0)
  assert.ok(choisies.some((p: any) => p.recette.id === reconfort.id))
  assert.deepEqual([avec.apercu.erreurs, avec.apercu.couverts.manquants], [[], []])

  // les lentilles remplacées par une autre recette, puis un autre plat remplacé en demandant du réconfortant : elles reviennent en première alternative
  const autre = (await call("GET", `/semaines/2026-W47/remplacer/${reconfort.id}`, undefined, f.jeton)).body[0]
  await call("POST", `/semaines/2026-W47/remplacer/${reconfort.id}`, { par: autre.id }, f.jeton)
  const cible = choisies.find((p: any) => p.recette.id !== reconfort.id)
  const alternatives = (await call("GET", `/semaines/2026-W47/remplacer/${cible.recette.id}?envie=reconfortant`, undefined, f.jeton)).body
  assert.equal(alternatives[0].id, reconfort.id)
  assert.equal((await call("GET", `/semaines/2026-W47/remplacer/${cible.recette.id}?envie=inconnue`, undefined, f.jeton)).status, 400)
  assert.equal((await call("POST", "/semaines/2026-W47/proposer", { envie: "inconnue" }, f.jeton)).status, 400)
})

test("when someone takes lunch away, the proposed week holds two dishes for the lunchbox, cold ones without a microwave", async () => {
  const boite = (nom: string, legume: string, froid: boolean) =>
    auCatalogue(recette(nom, "japonaise", { froid, ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }, { nom: legume, qte: 500, unite: "g" }, { nom: "œuf", qte: 6, unite: "piece" }, { nom: "huile d'olive", qte: 2, unite: "cs" }] }))
  const chaude = await boite("Boîte chaude au riz", "courgette", false)
  const froide = await boite("Salade froide au riz", "poivron rouge", true)
  const froide2 = await boite("Riz froid aux carottes", "carotte", true)
  assert.deepEqual([chaude.statut, froide.statut, froide2.statut], ["verifiee", "verifiee", "verifiee"])
  const pourBoite = new Set([chaude.id, froide.id, froide2.id])
  const f = await newFoyer()
  for (const r of (await call("GET", "/recettes", undefined, f.jeton)).body) {
    const scores = Object.fromEntries(vocabulaire.map((v) => [v.id, v.id === "boite" && pourBoite.has(r.id) ? 0.95 : 0.1]))
    await rawDb.query("insert into envies (recette_id, version, scores) values ($1, $2, $3::text::jsonb) on conflict (recette_id) do update set scores = excluded.scores", [r.id, VERSION, JSON.stringify(scores)])
  }
  const emporte = ["emporter", "maison", "emporter", "maison", "emporter", "maison", "emporter", "maison", "emporter", "maison", null, null, null, null]
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: emporte, micro_ondes: true } }, f.jeton)
  const avec = (await call("POST", "/semaines/2026-W48/proposer", {}, f.jeton)).body
  assert.equal(avec.pour_les_boites.length, 2)
  assert.ok(avec.pour_les_boites.every((id: string) => pourBoite.has(id)))
  assert.ok(avec.pour_les_boites.every((id: string) => avec.propositions.some((p: any) => p.recette.id === id && p.portions > 0)))

  // sans micro-ondes : les deux plats de boîte se mangent froids
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: emporte, micro_ondes: false } }, f.jeton)
  const froids = (await call("POST", "/semaines/2026-W48/proposer", {}, f.jeton)).body.pour_les_boites
  assert.deepEqual(new Set(froids), new Set([froide.id, froide2.id]))

  // personne n'emporte : aucun rôle
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(10) } }, f.jeton)
  assert.deepEqual((await call("POST", "/semaines/2026-W48/proposer", {}, f.jeton)).body.pour_les_boites, [])
})

test("after Découvrir, the liked recipes fill what the week still lacks, without touching the dishes already chosen", async () => {
  for (const [i, c] of cuisines.entries()) await auCatalogue(recette(`Catalogue ${i}`, c))
  const f = await newFoyer()
  const visibles = (await call("GET", "/recettes", undefined, f.jeton)).body
  const de = (nom: string) => visibles.find((r: any) => r.nom === nom).id
  const vide = (await call("GET", "/semaines/2026-W48", undefined, f.jeton)).body
  await call("PUT", `/semaines/2026-W48/recettes/${de("Catalogue 0")}`, { portions: 2 * vide.pas }, f.jeton)
  await call("PUT", `/semaines/2026-W48/recettes/${de("Catalogue 1")}`, { portions: vide.pas }, f.jeton)
  for (const nom of ["Catalogue 5", "Catalogue 6"]) await call("PUT", `/recettes/${de(nom)}/avis`, { avis: "aime" }, f.jeton)

  const r = await call("POST", "/semaines/2026-W48/completer", {}, f.jeton)
  assert.equal(r.status, 200)
  const portions = Object.fromEntries(r.body.propositions.filter((p: any) => p.portions > 0).map((p: any) => [p.recette.nom, p.portions]))
  assert.equal(portions["Catalogue 0"], 2 * vide.pas)
  assert.equal(portions["Catalogue 1"], vide.pas)
  assert.ok(r.body.ajoutees.length > 0 && r.body.ajoutees.every((n: string) => ["Catalogue 5", "Catalogue 6"].includes(n)))
  assert.equal(r.body.portions, r.body.objectif)
  assert.deepEqual(r.body.apercu.erreurs, [])

  // la semaine complète, rien de plus ne s'ajoute
  const encore = await call("POST", "/semaines/2026-W48/completer", {}, f.jeton)
  assert.deepEqual(encore.body.ajoutees, [])
  assert.equal(encore.body.portions, r.body.portions)
})

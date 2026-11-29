import { test } from "node:test"
import assert from "node:assert/strict"
import { copyFileSync, mkdtempSync, readdirSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { PGlite } from "@electric-sql/pglite"
import { migrate, type Db } from "./db.ts"
import { VERSION, vocabulaire } from "./envies.ts"
import { auCatalogue, call, newFoyer, rawDb, recette } from "./fixtures.ts"

test("a catalogue recipe is served once check passes, and shared by every household", async () => {
  const ok = await auCatalogue(recette("Dinde du catalogue", "levantine"))
  const brouillon = await auCatalogue(recette("Sriracha du catalogue", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }] }))
  assert.deepEqual([ok.statut, brouillon.statut], ["verifiee", "brouillon"])
  assert.deepEqual((await auCatalogue(recette("Dinde du catalogue", "levantine"))).nouvelle, false)
  for (const f of [await newFoyer(), await newFoyer("Autres", "Zoé")]) {
    const liste = (await call("GET", "/recettes", undefined, f.jeton)).body
    const r = liste.find((x: any) => x.id === ok.id)
    assert.deepEqual([r.catalogue, r.ingredients[2].nom, r.avis_foyer], [true, "tomate", null])
    assert.ok(!liste.some((x: any) => x.id === brouillon.id))
    assert.equal((await call("PUT", `/recettes/${brouillon.id}/avis`, { avis: "aime" }, f.jeton)).status, 404)
  }
})

test("editing a catalogue recipe makes a household copy that takes its place, the memo and hearts follow", async () => {
  const { id } = await auCatalogue(recette("Dinde à copier", "turque"))
  const f = await newFoyer()
  const autre = await newFoyer("Autres", "Zoé")
  await call("PUT", `/recettes/${id}/avis`, { avis: "aime" }, f.jeton)
  await call("PUT", `/recettes/${id}/memo`, { memo: "moins de sel" }, f.jeton)
  await call("PUT", `/semaines/2026-W40/recettes/${id}`, { portions: 4 }, f.jeton)
  assert.equal((await call("GET", "/recettes", undefined, autre.jeton)).body.find((x: any) => x.id === id).memo, "")
  const copie = (await call("PUT", `/recettes/${id}`, recette("Dinde à ma façon", "turque"), f.jeton)).body
  assert.notEqual(copie.id, id)
  assert.deepEqual([copie.catalogue, copie.nom, copie.memo, copie.avis_foyer], [false, "Dinde à ma façon", "moins de sel", "match"])
  const liste = (await call("GET", "/recettes", undefined, f.jeton)).body
  assert.ok(!liste.some((x: any) => x.id === id))
  const semaine = (await call("GET", "/semaines/2026-W40", undefined, f.jeton)).body
  assert.deepEqual(semaine.propositions.map((p: any) => [p.recette.id, p.portions]), [[copie.id, 4]])
  // l'original reste intact pour les autres foyers
  assert.equal((await call("GET", "/recettes", undefined, autre.jeton)).body.find((x: any) => x.id === id).nom, "Dinde à copier")
})

test("a household match needs every member with a phone; one like shows the other an « à convaincre » card first", async () => {
  const f = await newFoyer()
  const j = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  await call("POST", "/membres", { nom: "Enfant" }, f.jeton)
  const ids: string[] = []
  for (const nom of ["Carte A", "Carte B", "Carte C"]) ids.push((await auCatalogue(recette(nom, "grecque"))).id)
  const cartes = async (jeton: string) => (await call("GET", "/decouvrir?n=30", undefined, jeton)).body.map((r: any) => r.id)
  const avant = await cartes(j.jeton)
  assert.ok(ids.every((id) => avant.includes(id)))
  await call("PUT", `/recettes/${ids[2]}/avis`, { avis: "aime" }, f.jeton)
  await call("PUT", `/recettes/${ids[1]}/avis`, { avis: "passe" }, f.jeton)
  assert.ok(!(await cartes(f.jeton)).some((id: string) => ids.slice(1).includes(id)))
  const chezElle = await cartes(j.jeton)
  assert.equal(chezElle[0], ids[2])
  assert.equal((await call("GET", "/recettes", undefined, j.jeton)).body.find((x: any) => x.id === ids[2]).avis_foyer, "a_convaincre")
  await call("PUT", `/recettes/${ids[2]}/avis`, { avis: "aime" }, j.jeton)
  assert.equal((await call("GET", "/recettes", undefined, f.jeton)).body.find((x: any) => x.id === ids[2]).avis_foyer, "match")
  assert.equal((await call("GET", "/decouvrir?n=0", undefined, f.jeton)).status, 400)
})

test("discovery leaves out what the household can't eat or cook", async () => {
  const f = await newFoyer()
  const airfryer = (await auCatalogue(recette("Dinde airfryer", "américaine"), { equipement: ["airfryer"] })).id
  const four = (await auCatalogue(recette("Dinde au four", "américaine"), { equipement: ["four"] })).id
  const saumon = (await auCatalogue(recette("Saumon riz", "japonaise", { ingredients: [{ nom: "saumon", qte: 500, unite: "g" }, { nom: "riz basmati", qte: 300, unite: "g" }] }))).id
  await call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes: ["poissons"] } }, f.jeton)
  const vues = (await call("GET", "/decouvrir?n=30", undefined, f.jeton)).body.map((r: any) => r.id)
  assert.deepEqual([vues.includes(airfryer), vues.includes(four), vues.includes(saumon)], [false, true, false])
  await call("PUT", "/foyer/reglages", { equipement: ["airfryer"] }, f.jeton)
  const apres = (await call("GET", "/decouvrir?n=30", undefined, f.jeton)).body.map((r: any) => r.id)
  assert.deepEqual([apres.includes(airfryer), apres.includes(four)], [true, false])
})

test("the discover deck learns the household taste: after liking comfort dishes and passing a light one, the next comfort dish comes first", async () => {
  const legumes = ["navet", "chou vert", "potimarron", "poireau", "aubergine", "poivron rouge", "courgette"]
  const plat = (nom: string, legume: string) =>
    auCatalogue(recette(nom, "géorgienne", { ingredients: [{ nom: "lentilles vertes", qte: 300, unite: "g" }, { nom: legume, qte: 600, unite: "g" }, { nom: "oignon jaune", qte: 150, unite: "g" }, { nom: "huile d'olive", qte: 2, unite: "cs" }] }))
  const crees = [...(await Promise.all(legumes.slice(0, 4).map((l) => plat(`Mijoté de ${l}`, l)))), ...(await Promise.all(legumes.slice(4).map((l) => plat(`Salade de ${l}`, l))))]
  assert.ok(crees.every((r) => r.statut === "verifiee"))
  const ids = crees.map((r) => r.id)
  const PROFILS = { mijote: { reconfortant: 0.9, frais_leger: 0.1 }, salade: { reconfortant: 0.1, frais_leger: 0.9 }, autre: {} }
  const profil = (id: string) => PROFILS[ids.indexOf(id) < 0 ? "autre" : ids.indexOf(id) < 4 ? "mijote" : "salade"]
  const f = await newFoyer()
  for (const r of (await call("GET", "/recettes", undefined, f.jeton)).body) {
    const scores = { ...Object.fromEntries(vocabulaire.map((v) => [v.id, 0.5])), ...profil(r.id) }
    await rawDb.query("insert into envies (recette_id, version, scores) values ($1, $2, $3::text::jsonb) on conflict (recette_id) do update set scores = excluded.scores", [r.id, VERSION, JSON.stringify(scores)])
  }
  for (const id of ids.slice(0, 3)) await call("PUT", `/recettes/${id}/avis`, { avis: "aime" }, f.jeton)
  await call("PUT", `/recettes/${ids[4]}/avis`, { avis: "passe" }, f.jeton)
  const cartes = (await call("GET", "/decouvrir?n=4", undefined, f.jeton)).body.map((r: any) => r.id)
  assert.equal(cartes[0], ids[3])
})

test("migrating turns the stored catalogue checks into problems, severity read from their list", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "024")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const ancien = {
    erreurs: ["[catalogue] ingrédient inconnu : \"sriracha\" (Plat)", "[regime] la recette n'est pas végétarien", "[doublon] même plat que « Gratin » (distance 0.00)", "sans préfixe"],
    alertes: ["[repas] lundi soir : rien de prévu pour Karim", "[à éviter] Plat : tomate — Inès n'aime pas"],
  }
  const [{ id }] = await db.query("insert into recettes (foyer_id, contenu) values (null, '{}') returning id")
  await db.query("insert into catalogue_meta (recette_id, controle) values ($1, $2::text::jsonb)", [id, JSON.stringify(ancien)])
  const [vide] = await db.query("insert into recettes (foyer_id, contenu) values (null, '{}') returning id")
  await db.query("insert into catalogue_meta (recette_id) values ($1)", [vide.id])
  await migrate(db)
  const lus = await db.query("select recette_id, controle from catalogue_meta")
  assert.deepEqual(lus.find((x) => x.recette_id === id).controle, {
    erreurs: [
      { code: "catalogue", bloquante: true, texte: "ingrédient inconnu : \"sriracha\" (Plat)" },
      { code: "regime", bloquante: true, texte: "la recette n'est pas végétarien" },
      { code: "doublon", bloquante: true, texte: "même plat que « Gratin » (distance 0.00)" },
      { code: null, bloquante: true, texte: "sans préfixe" },
    ],
    alertes: [
      { code: "repas", bloquante: false, texte: "lundi soir : rien de prévu pour Karim" },
      { code: "à éviter", bloquante: false, texte: "Plat : tomate — Inès n'aime pas" },
    ],
  })
  assert.deepEqual(lus.find((x) => x.recette_id === vide.id).controle, {})
})

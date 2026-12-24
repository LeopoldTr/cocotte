import { copyFileSync, mkdtempSync, readdirSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { createApp, loadAdded, loadData } from "./app.ts"
import { migrate, type Db } from "./db.ts"
import { AVANT, call, rawDb, newFoyer, recette } from "./fixtures.ts"

test("the catalog is served for ingredient autocomplete", async () => {
  const f = await newFoyer()
  const r = await call("GET", "/catalogue", undefined, f.jeton)
  assert.equal(r.status, 200)
  const aubergine = r.body.find((x: any) => x.nom === "aubergine")
  assert.deepEqual(Object.keys(aubergine).sort(), ["alias", "allergenes", "candidats", "cat", "g_par_cs", "icone", "kcal", "nom", "placard", "poids_piece", "prix", "rayon", "statut", "unite"])
  assert.equal(aubergine.kcal, 22.9)
  assert.deepEqual(aubergine.allergenes, [])
  assert.deepEqual(r.body.find((x: any) => x.nom === "beurre doux").allergenes, ["lait"])
  assert.ok(r.body.length > 300)
})

test("a « ne mange pas » term previews what it catches in the catalog", async () => {
  const f = await newFoyer()
  const r = await call("GET", `/catalogue/correspondances?terme=${encodeURIComponent(" champignons ")}`, undefined, f.jeton)
  assert.deepEqual([r.status, r.body], [200, { terme: "champignons", articles: ["champignon de Paris", "shiitaké"] }])
  assert.deepEqual((await call("GET", "/catalogue/correspondances?terme=alcool", undefined, f.jeton)).body, { terme: "alcool", articles: [] })
  assert.equal((await call("GET", "/catalogue/correspondances", undefined, f.jeton)).status, 400)
  assert.equal((await call("GET", "/catalogue/correspondances?terme=lait")).status, 401)
})

const SRIRACHA = { cat: "condiment", unite: "g", prix: 12, vendu_par: 200, rayon: "Épicerie du monde", placard: true, icone: "sriracha-bottle", statut: "a_valider", candidats: ["11100"] }

const appelsDe = (app: ReturnType<typeof createApp>) => async (method: string, path: string, body: unknown, jeton: string) => {
  const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${jeton}` }, body: body === undefined ? undefined : JSON.stringify(body) })
  return { status: res.status, body: await res.json() }
}

test("an unknown ingredient is refused, a learned one stays usable, validated and survives a restart", async () => {
  const f = await newFoyer()
  const inconnu = recette("Piquant", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }] })
  const refus = await call("POST", "/recettes", inconnu, f.jeton)
  assert.deepEqual([refus.status, refus.body.erreurs], [422, ["ingredients.0.nom : « sriracha » absent du catalogue"]])

  await rawDb.query("insert into ingredients (nom, item, foyer_id) values ('sriracha', $1::text::jsonb, $2)", [JSON.stringify(SRIRACHA), f.foyer.id])
  await rawDb.query("insert into ingredient_alias (alias, nom) values ('tomates rondes', 'tomate')")
  const data = loadData(new URL("..", import.meta.url))
  await loadAdded(rawDb, data.catalog)
  const req = appelsDe(createApp({ now: AVANT, db: rawDb, data }))
  const r = await req("POST", "/recettes", recette("Piquant", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }, { nom: "tomates rondes", qte: 300, unite: "g" }] }), f.jeton)
  assert.equal(r.status, 201)
  assert.deepEqual(r.body.ingredients.map((l: any) => l.nom), ["sriracha", "tomate"])
  assert.deepEqual(r.body.sans_ciqual, ["sriracha"])
  const sriracha = (await req("GET", "/catalogue", undefined, f.jeton)).body.find((x: any) => x.nom === "sriracha")
  assert.equal(sriracha.statut, "a_valider")
  // appris sans allergènes : inconnus, pas absents
  assert.equal(sriracha.allergenes, null)
  assert.equal(sriracha.candidats[0].code, "11100")

  assert.equal((await req("PUT", "/ingredients/tomate", { ciqual: "11100" }, f.jeton)).status, 404, "les entrées vérifiées ne se modifient pas")
  const ok = await req("PUT", "/ingredients/sriracha", { ciqual: "11100" }, f.jeton)
  assert.equal(ok.status, 200)
  assert.equal(ok.body.statut, undefined)

  const restarted = loadData(new URL("..", import.meta.url))
  await loadAdded(rawDb, restarted.catalog)
  assert.equal(restarted.catalog.sriracha.ciqual, "11100")
  assert.ok(restarted.catalog.tomate.alias?.includes("tomates rondes"))
  assert.deepEqual([restarted.catalog.sriracha.appris, restarted.catalog.tomate.appris], [true, undefined])
})

test("a learned ingredient waits for validation only in the household that learned it, the others cannot change it", async () => {
  const a = await newFoyer("Apprend", "Léa")
  const b = await newFoyer("Voisins", "Zoé")
  const yuzu = { cat: "fruit", unite: "piece", prix: 2, poids_piece: 80, rayon: "Fruits et légumes", allergenes: [], animal: [], icone: "yuzu", statut: "a_valider", candidats: ["13010"] }
  await rawDb.query("insert into ingredients (nom, item, foyer_id) values ('yuzu', $1::text::jsonb, $2)", [JSON.stringify(yuzu), a.foyer.id])
  const data = loadData(new URL("..", import.meta.url))
  await loadAdded(rawDb, data.catalog)
  const req = appelsDe(createApp({ now: AVANT, db: rawDb, data }))
  assert.equal((await req("POST", "/recettes", recette("Yuzu", "japonaise", { ingredients: [{ nom: "yuzu", qte: 1, unite: "piece" }] }), a.jeton)).status, 201)
  const vu = async (jeton: string) => (await req("GET", "/catalogue", undefined, jeton)).body.find((x: any) => x.nom === "yuzu")
  assert.deepEqual([(await vu(a.jeton)).statut, (await vu(a.jeton)).candidats.length], ["a_valider", 1])
  assert.deepEqual([(await vu(b.jeton)).statut, (await vu(b.jeton)).candidats], [null, []])
  assert.equal((await req("PUT", "/ingredients/yuzu", { ciqual: "13010" }, b.jeton)).status, 404)
  assert.equal((await req("PUT", "/ingredients/yuzu", { ciqual: "13010" }, a.jeton)).status, 200)
})

test("migrating gives the ingredients already learned to the oldest household", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "009")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const foyer = async (code: string, cree_le: string) => (await db.query("insert into foyers (nom, code, reglages, cree_le) values ('F', $1, '{}', $2) returning id", [code, cree_le]))[0].id
  await foyer("BBBB2222", "2026-10-01")
  const ancien = await foyer("AAAA2222", "2026-09-01")
  await db.query("insert into ingredients (nom, item) values ('sriracha', '{}')")
  await migrate(db)
  assert.deepEqual(await db.query("select nom, foyer_id from ingredients"), [{ nom: "sriracha", foyer_id: ancien }])
  await db.query("delete from foyers where id = $1", [ancien])
  assert.deepEqual(await db.query("select foyer_id from ingredients"), [{ foyer_id: null }])
})

test("migrating splits potatoes, apples and pasta in the recipes, by what the recipe does with them", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "025")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const [{ id }] = await db.query("insert into foyers (nom, code, reglages) values ('F', 'CCCC3333', '{}') returning id")
  const ajoute = (nom: string, etape: string, ...ing: string[]) =>
    db.query("insert into recettes (foyer_id, contenu) values ($1, $2::text::jsonb)", [id, JSON.stringify({ nom, ingredients: ["sel", ...ing].map((n) => ({ nom: n, qte: 1, unite: "g" })), etapes: [{ texte: etape, min: 5 }] })])
  await ajoute("Hachis parmentier", "Cuire.", "pomme de terre")
  await ajoute("Poulet et légumes", "Écraser les pommes de terre à la fourchette.", "pomme de terre")
  await ajoute("Salade tiède", "Cuire à la vapeur.", "pomme de terre", "pomme", "pâtes")
  await ajoute("Crumble", "Enfourner.", "pomme")
  await ajoute("Spaghetti bolognaise", "Cuire les pâtes.", "pâtes")
  for (const [alias, nom] of [["patates", "pomme de terre"], ["golden", "pomme"], ["penne", "pâtes"]]) await db.query("insert into ingredient_alias (alias, nom) values ($1, $2)", [alias, nom])
  await migrate(db)
  const noms = await db.query<{ nom: string; ing: string[] }>("select contenu->>'nom' as nom, array(select x->>'nom' from jsonb_array_elements(contenu->'ingredients') x) as ing from recettes order by nom")
  assert.deepEqual(noms, [
    { nom: "Crumble", ing: ["sel", "pomme à cuire"] },
    { nom: "Hachis parmentier", ing: ["sel", "pomme de terre à chair tendre"] },
    { nom: "Poulet et légumes", ing: ["sel", "pomme de terre à chair tendre"] },
    { nom: "Salade tiède", ing: ["sel", "pomme de terre à chair ferme", "pomme à croquer", "pâtes courtes"] },
    { nom: "Spaghetti bolognaise", ing: ["sel", "pâtes longues"] },
  ])
  assert.deepEqual(await db.query("select alias, nom from ingredient_alias order by alias"), [
    { alias: "golden", nom: "pomme à croquer" },
    { alias: "patates", nom: "pomme de terre à chair ferme" },
    { alias: "penne", nom: "pâtes courtes" },
  ])
})

test("migrating reclassifies the split potatoes and apples by the recipe's name only, leaving recipes written since", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "026")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const [{ id }] = await db.query("insert into foyers (nom, code, reglages) values ('F', 'DDDD4444', '{}') returning id")
  const ajoute = (nom: string, ing: string, cree_le = "2026-11-01") =>
    db.query("insert into recettes (foyer_id, contenu, cree_le) values ($1, $2::text::jsonb, $3)", [id, JSON.stringify({ nom, ingredients: [{ nom: "sel", qte: 1, unite: "g" }, { nom: ing, qte: 1, unite: "g" }], etapes: [] }), cree_le])
  await ajoute("Tortilla dorée", "pomme de terre à chair tendre")
  await ajoute("Parmentier blanc", "pomme de terre à chair ferme")
  await ajoute("Couscous croquant, pomme", "pomme à cuire")
  await ajoute("Côtes de porc aux pommes", "pomme à croquer")
  await ajoute("Gratin du jour", "pomme de terre à chair tendre", "2026-11-09")
  await migrate(db)
  const noms = await db.query<{ nom: string; ing: string }>("select contenu->>'nom' as nom, contenu->'ingredients'->1->>'nom' as ing from recettes order by nom")
  assert.deepEqual(noms, [
    { nom: "Couscous croquant, pomme", ing: "pomme à croquer" },
    { nom: "Côtes de porc aux pommes", ing: "pomme à cuire" },
    { nom: "Gratin du jour", ing: "pomme de terre à chair tendre" },
    { nom: "Parmentier blanc", ing: "pomme de terre à chair tendre" },
    { nom: "Tortilla dorée", ing: "pomme de terre à chair ferme" },
  ])
})

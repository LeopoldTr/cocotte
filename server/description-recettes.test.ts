import { test } from "node:test"
import assert from "node:assert/strict"
import { copyFileSync, mkdtempSync, readdirSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { PGlite } from "@electric-sql/pglite"
import { errs, data, menu, plat } from "../bc/fixtures.ts"
import type { Menu } from "../bc/types.ts"
import { migrate, type Db } from "./db.ts"

const MIGRATIONS = new URL("./migrations/", import.meta.url)
const DESCRIPTION = readdirSync(MIGRATIONS).find((f) => f.endsWith("_description_recettes.sql"))!

// la base d'avant la séparation, remplie, puis la migration seule
async function migree(noms: string[], ecartee: string) {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  for (const f of readdirSync(MIGRATIONS).filter((f) => f.endsWith(".sql") && f < DESCRIPTION)) copyFileSync(new URL(f, MIGRATIONS), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const [{ id }] = await db.query("insert into foyers (nom, code, reglages) values ('F', 'C', '{}') returning id")
  for (const nom of noms) await db.query("insert into recettes (foyer_id, contenu) values ($1, $2::text::jsonb)", [id, JSON.stringify({ nom, cuisine: "levantine" })])
  // un catalogue partagé : sans foyer
  await db.query("insert into recettes (foyer_id, contenu) values (null, $1::text::jsonb)", [JSON.stringify({ nom: "Dal (coco, épinards)", cuisine: "indienne" })])
  const passe: Menu = { semaine: "2026-W39", params: { portions: 2, plats: 1, budget: 0 }, plats: noms.map((nom, i) => plat({ id: String(i), nom })) }
  await db.query("insert into semaines (foyer_id, semaine, budget, menu, ecartees) values ($1, '2026-W39', 0, $2::text::jsonb, $3::text::jsonb)", [id, JSON.stringify(passe), JSON.stringify([{ nom: ecartee, raison: "trop épicé" }])])
  await db.query("insert into semaines (foyer_id, semaine, budget) values ($1, '2026-W38', 0)", [id])
  copyFileSync(new URL(DESCRIPTION, MIGRATIONS), join(dir, DESCRIPTION))
  await migrate(db, pathToFileURL(dir + "/"))
  return db
}

const NOMS = [
  "Bourguignon au vin rouge",
  "Poulet grec (citron, origan, riz)",
  "Mercimek köftesi (boulettes lentilles corail-boulgour), laitue, tomates et menthe",
  "Curry (sauce (très) piquante) et riz",
  "Dal (lentilles corail) et riz (basmati)",
  "Tajine (sans fin",
]

test("la migration sépare le nom de sa description, catalogue partagé compris", async () => {
  const db = await migree(NOMS, "Poulet grec (citron, origan, riz)")
  const rows = await db.query<{ nom: string; description: string }>("select contenu->>'nom' as nom, contenu->>'description' as description from recettes order by cree_le, contenu->>'nom'")
  assert.deepEqual(
    rows.map((r) => [r.nom, r.description]).sort(),
    [
      ["Bourguignon au vin rouge", ""],
      ["Curry", "sauce (très) piquante et riz"],
      ["Dal", "coco, épinards"],
      ["Dal", "lentilles corail et riz (basmati)"],
      ["Mercimek köftesi", "boulettes lentilles corail-boulgour, laitue, tomates et menthe"],
      ["Poulet grec", "citron, origan, riz"],
      ["Tajine", "sans fin"],
    ],
  )
  const [s] = await db.query("select menu, ecartees from semaines where menu is not null")
  assert.deepEqual(s.menu.plats.map((p: { nom: string }) => p.nom), ["Bourguignon au vin rouge", "Poulet grec", "Mercimek köftesi", "Curry", "Dal", "Tajine"])
  assert.equal(s.menu.plats[1].cuisine, "levantine")
  assert.deepEqual(s.ecartees, [{ nom: "Poulet grec", raison: "trop épicé" }])
  assert.deepEqual(await db.query("select menu, ecartees from semaines where menu is null"), [{ menu: null, ecartees: [] }])
  assert.deepEqual(await db.query("select to_regproc('separer_nom') as f"), [{ f: null }])
})

test("une recette migrée reste bloquée par l'historique migré où elle a été cuisinée", async () => {
  const db = await migree(["Poulet grec (citron, origan, riz)"], "")
  const [{ contenu }] = await db.query("select contenu from recettes where foyer_id is not null")
  const history = (await db.query<{ menu: Menu }>("select menu from semaines where menu is not null")).map((r) => r.menu)
  assert.deepEqual(errs(menu({ plats: [plat({ nom: contenu.nom })] }), "[historique]", data({ history })), ["[historique] Poulet grec : déjà fait en 2026-W39"])
})

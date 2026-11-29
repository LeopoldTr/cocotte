import { test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { migrate, type Db } from "./db.ts"
import { structurerExistantes } from "./etapes.ts"

test("recipes and cooking sessions written before structured steps get them once, at startup", async () => {
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db)
  const [{ id }] = await db.query<{ id: string }>("insert into foyers (nom, code, reglages) values ('F', 'C', '{}') returning id")
  const etapes = [{ texte: "Verser 30 ml d'huile ; mijoter 20 min.", min: 25 }]
  await db.query("insert into recettes (foyer_id, contenu) values ($1, $2::text::jsonb)", [id, JSON.stringify({ nom: "Dal", etapes })])
  // le catalogue partagé, une recette sans étapes et une semaine d'un ancien déroulé orchestré (attente), une sans menu
  await db.query("insert into recettes (foyer_id, contenu) values (null, $1::text::jsonb)", [JSON.stringify({ nom: "Curry", etapes })])
  await db.query("insert into recettes (foyer_id, contenu) values (null, $1::text::jsonb)", [JSON.stringify({ nom: "Vide", etapes: [] })])
  const session = [{ texte: "Cuire jusqu'à ce que ce soit tendre.", min: 30, attente: 25, pour: ["r"], fait: true }]
  await db.query("insert into semaines (foyer_id, semaine, budget, menu) values ($1, '2026-W39', 0, $2::text::jsonb)", [id, JSON.stringify({ semaine: "2026-W39", plats: [], session })])
  await db.query("insert into semaines (foyer_id, semaine, budget) values ($1, '2026-W40', 0)", [id])

  assert.deepEqual(await structurerExistantes(db), { recettes: 2, semaines: 1 })
  const recettes = await db.query<{ contenu: { etapes: unknown[] } }>("select contenu from recettes where contenu->>'nom' <> 'Vide'")
  for (const r of recettes)
    assert.deepEqual(r.contenu.etapes, [
      {
        texte: "Verser 30 ml d'huile ; mijoter 20 min.",
        min: 25,
        gestes: [
          [{ texte: "Verser " }, { qte: 30, unite: "ml" }, { texte: " d'huile" }],
          [{ texte: "mijoter " }, { valeur: 20, unite: "min" }, { texte: "." }],
        ],
        minuteurs: [{ min: 20 }],
      },
    ])
  const [s] = await db.query<{ menu: { session: unknown[] } }>("select menu from semaines where semaine = '2026-W39'")
  // ce qui était coché le reste
  assert.deepEqual(s.menu.session, [{ ...session[0], gestes: [[{ texte: "Cuire jusqu'à ce que ce soit tendre." }]], minuteurs: [{ min: 25 }] }])
  assert.deepEqual(await structurerExistantes(db), { recettes: 0, semaines: 0 })
})

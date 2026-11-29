import { test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { migrate, type Db } from "./db.ts"

test("a failing migration leaves nothing half-applied", async () => {
  const { mkdtempSync, writeFileSync } = await import("node:fs")
  const { tmpdir } = await import("node:os")
  const { join } = await import("node:path")
  const { pathToFileURL } = await import("node:url")
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  writeFileSync(join(dir, "001_ok.sql"), "create table a (x int);")
  writeFileSync(join(dir, "002_bad.sql"), "create table b (x int);\nselect 1 / 0;")
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await assert.rejects(migrate(db, pathToFileURL(dir + "/")))
  assert.deepEqual((await db.query("select nom from migrations")).map((r) => r.nom), ["001_ok.sql"])
  assert.deepEqual(await db.query("select to_regclass('b') as t"), [{ t: null }])
})

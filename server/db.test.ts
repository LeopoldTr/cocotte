import { test } from "node:test"
import assert from "node:assert/strict"
import { baseVide } from "./bases-tests.ts"
import { migrate } from "./db.ts"

test("a failing migration leaves nothing half-applied", async () => {
  const { mkdtempSync, writeFileSync } = await import("node:fs")
  const { tmpdir } = await import("node:os")
  const { join } = await import("node:path")
  const { pathToFileURL } = await import("node:url")
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  writeFileSync(join(dir, "001_ok.sql"), "create table a (x int);")
  writeFileSync(join(dir, "002_bad.sql"), "create table b (x int);\nselect 1 / 0;")
  const db = await baseVide()
  await assert.rejects(migrate(db, pathToFileURL(dir + "/")))
  assert.deepEqual((await db.query("select nom from migrations")).map((r) => r.nom), ["001_ok.sql"])
  assert.deepEqual(await db.query("select to_regclass('b') as t"), [{ t: null }])
})

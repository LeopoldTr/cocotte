import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { main } from "./bc.ts"

test("history ignores files that are not week files", async () => {
  const { mkdtempSync, mkdirSync, cpSync, writeFileSync } = await import("node:fs")
  const { tmpdir } = await import("node:os")
  const { join } = await import("node:path")
  const root = mkdtempSync(join(tmpdir(), "bc-"))
  cpSync(new URL("./data", import.meta.url), join(root, "data"), { recursive: true })
  mkdirSync(join(root, "menus"))
  const real = JSON.parse(readFileSync(new URL("./menus/2026-W40.json", import.meta.url), "utf8"))
  writeFileSync(join(root, "menus", "2026-W40.json"), JSON.stringify(real))
  writeFileSync(join(root, "menus", "2026-W39.draft.json"), JSON.stringify({ ...real, semaine: "2026-W39" }))
  const log = console.log
  let out = ""
  console.log = (s: string) => (out += s)
  try {
    assert.equal(main(["check", "2026-W40"], root), 0)
  } finally {
    console.log = log
  }
  assert.doesNotMatch(out, /\[historique\]/)
})

import { mkdtempSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { AVANT, call, newFoyer, rawDb, recette } from "./fixtures.ts"

test("readiness follows the database without leaking why, liveness does not", async () => {
  assert.deepEqual((await call("GET", "/pret")).body, { ok: true })
  const pannes = [() => Promise.reject(new Error("password authentication failed")), () => new Promise<never>(() => {})]
  for (const query of pannes) {
    const app = createApp({ db: { query, exec: rawDb.exec }, data: loadData(new URL("..", import.meta.url)) })
    const r = await app.request("/pret")
    assert.equal(r.status, 503)
    assert.deepEqual(await r.json(), { ok: false })
    assert.equal((await app.request("/sante")).status, 200)
  }
})

test("the latest app release is public", async () => {
  assert.equal((await call("GET", "/app/version")).status, 404)
  const releases = mkdtempSync(join(tmpdir(), "releases-"))
  writeFileSync(join(releases, "version.json"), JSON.stringify({ build: 42 }))
  writeFileSync(join(releases, "batch-cooking.apk"), "apk")
  const app = createApp({ now: AVANT, db: rawDb, data: loadData(new URL("..", import.meta.url)), releases })
  assert.deepEqual(await (await app.request("/app/version")).json(), { build: 42 })
  const apk = await app.request("/app/batch-cooking.apk")
  assert.equal(apk.headers.get("content-type"), "application/vnd.android.package-archive")
})

test("the privacy policy and the data deletion page are public", async () => {
  for (const page of ["/confidentialite", "/suppression"]) {
    const r = await createApp({ now: AVANT, db: rawDb, data: loadData(new URL("..", import.meta.url)) }).request(page)
    assert.equal(r.status, 200)
    assert.match(await r.text(), /leopold\.tripot@gmail\.com/)
  }
})

test("an illustration is served from the database, and nothing else is", async () => {
  const f = await newFoyer("Famille Image", "Alex")
  const r = (await call("POST", "/recettes", recette("Dinde tomate", "levantine"), f.jeton)).body
  await rawDb.query("insert into illustrations (recette_id, image) values ($1, $2)", [r.id, new TextEncoder().encode("image de Dinde tomate")])
  const image = await createApp({ now: AVANT, db: rawDb, data: loadData(new URL("..", import.meta.url)) }).request(`/illustrations/${r.id}.webp`)
  assert.equal(image.headers.get("content-type"), "image/webp")
  assert.equal(await image.text(), "image de Dinde tomate")
  assert.equal((await call("GET", "/illustrations/00000000-0000-0000-0000-000000000000.webp")).status, 404)
  assert.equal((await call("GET", "/illustrations/------------------------------------.webp")).status, 404)
})

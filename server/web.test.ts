import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { AVANT, call, rawDb } from "./fixtures.ts"

const publie = () => {
  const releases = mkdtempSync(join(tmpdir(), "releases-"))
  mkdirSync(join(releases, "web/assets"), { recursive: true })
  writeFileSync(join(releases, "web/index.html"), "<html>cocotte</html>")
  writeFileSync(join(releases, "web/main.dart.js"), "main()")
  writeFileSync(join(releases, "web/assets/logo.webp"), "logo")
  // au-dessus du seuil de compress() (1 Ko)
  writeFileSync(join(releases, "web/gros.js"), "main();".repeat(400))
  writeFileSync(join(releases, "version.json"), "{}")
  return createApp({ now: AVANT, db: rawDb, data: loadData(new URL("..", import.meta.url)), releases })
}

test("the web app is public, with its files under /web/", async () => {
  assert.equal((await call("GET", "/web/")).status, 404)
  const app = publie()
  const racine = await app.request("/web")
  assert.equal(racine.status, 308)
  assert.equal(racine.headers.get("location"), "/web/")
  const page = await app.request("/web/?code=7TUK9D6T")
  assert.equal(page.headers.get("content-type"), "text/html; charset=utf-8")
  assert.equal(await page.text(), "<html>cocotte</html>")
  assert.equal((await app.request("/web/main.dart.js")).headers.get("content-type"), "text/javascript; charset=utf-8")
  assert.equal(await (await app.request("/web/assets/logo.webp")).text(), "logo")
  assert.equal((await app.request("/web/absent.js")).status, 404)
  assert.equal((await app.request("/web/assets")).status, 404)
  assert.equal((await app.request("/web/%E0%A4%A")).status, 404)
})

test("a web file already in the browser is not sent again", async () => {
  const app = publie()
  const premier = await app.request("/web/main.dart.js")
  assert.equal(premier.headers.get("cache-control"), "no-cache")
  const etag = premier.headers.get("etag")!
  const second = await app.request("/web/main.dart.js", { headers: { "if-none-match": etag } })
  assert.equal(second.status, 304)
  assert.equal(await second.text(), "")
})

test("the weakened etag sent back by a browser after compression still answers 304", async () => {
  const app = publie()
  const premier = await app.request("/web/gros.js", { headers: { "accept-encoding": "gzip" } })
  assert.equal(premier.headers.get("content-encoding"), "gzip")
  const etag = premier.headers.get("etag")!
  assert.match(etag, /^W\//)
  for (const ifNoneMatch of [etag, `"autre", ${etag}`, "*"]) {
    const second = await app.request("/web/gros.js", { headers: { "accept-encoding": "gzip", "if-none-match": ifNoneMatch } })
    assert.equal(second.status, 304, ifNoneMatch)
  }
  assert.equal((await app.request("/web/gros.js", { headers: { "if-none-match": 'W/"autre"' } })).status, 200)
})

test("the web route never reads outside its folder", async () => {
  const app = publie()
  for (const chemin of ["/web/../version.json", "/web/%2e%2e/version.json", "/web/..%2fversion.json", "/web/assets/../../version.json"])
    assert.notEqual((await app.request(chemin)).status, 200, chemin)
  // un octet nul ou un « % » isolé : 404, pas 500
  for (const chemin of ["/web/%00", "/web/index.html%00.js", "/web/%E0%A4%A"]) assert.equal((await app.request(chemin)).status, 404, chemin)
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { gunzipSync } from "node:zlib"
import { app, call, newFoyer, recette } from "./fixtures.ts"

test("requests without a valid token are rejected", async () => {
  assert.equal((await call("GET", "/moi")).status, 401)
  assert.equal((await call("GET", "/moi", undefined, "faux")).status, 401)
})

test("invalid bodies are rejected with readable errors", async () => {
  const r = await call("POST", "/foyers", { nom: "" })
  assert.equal(r.status, 400)
  assert.ok(r.body.erreurs.some((e: string) => e.startsWith("nom")))
  assert.ok(r.body.erreurs.some((e: string) => e.startsWith("membre")))
})

test("oversized bodies and fields are refused before touching the database", async () => {
  assert.equal((await call("POST", "/foyers", { nom: "x".repeat(70_000), membre: "L" })).status, 413)
  assert.equal((await call("POST", "/foyers", { nom: "x".repeat(201), membre: "L" })).status, 400)
  assert.equal((await call("POST", "/foyers", { nom: "a\u0000b", membre: "L" })).status, 400)
  const f = await newFoyer()
  const many = recette("Trop", "levantine", { ingredients: Array.from({ length: 101 }, () => ({ nom: "tomate", qte: 1, unite: "g" })) })
  assert.equal((await call("POST", "/recettes", many, f.jeton)).status, 400)
  assert.equal((await call("GET", "/semaines/2026-W99", undefined, f.jeton)).status, 400)
})

test("large responses are gzipped for clients that accept it", async () => {
  const f = await newFoyer()
  const res = await app.request("/catalogue", { headers: { authorization: `Bearer ${f.jeton}`, "accept-encoding": "gzip" } })
  assert.equal(res.headers.get("content-encoding"), "gzip")
  assert.ok(Object.keys(JSON.parse(gunzipSync(Buffer.from(await res.arrayBuffer())).toString())).length > 100)
})

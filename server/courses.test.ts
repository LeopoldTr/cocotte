import { test } from "node:test"
import assert from "node:assert/strict"
import { call, newFoyer, recette } from "./fixtures.ts"

test("shopping ticks are shared by the household, and a tick whose purchase changed since is no longer up to date", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  const r = (await call("POST", "/recettes", recette("Courses", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 2 }, f.jeton)
  const riz = (await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)).body.rapport.courses.find((c: any) => c.nom === "riz basmati")
  const put = await call("PUT", "/semaines/2026-W45/courses/riz%20basmati", { coche: true, achat: riz.achat }, f.jeton)
  assert.deepEqual([put.status, put.body], [200, { nom: "riz basmati", coche: true, acheter: false, achat: riz.achat, par: "Alex" }])
  let week = (await call("GET", "/semaines/2026-W45", undefined, sam.jeton)).body
  assert.deepEqual(week.cochees, [{ nom: "riz basmati", achat: riz.achat, par: "Alex", acheter: false, a_jour: true }])

  // plus de portions, plus de riz : la coche d'avant ne vaut plus
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 8 }, f.jeton)
  await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)
  week = (await call("GET", "/semaines/2026-W45", undefined, sam.jeton)).body
  assert.notEqual(week.rapport.courses.find((c: any) => c.nom === "riz basmati").achat, riz.achat)
  assert.deepEqual(week.cochees, [{ nom: "riz basmati", achat: riz.achat, par: "Alex", acheter: false, a_jour: false }])

  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz%20basmati", { coche: false }, sam.jeton)).status, 200)
  assert.deepEqual((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.cochees, [])
  const autre = await newFoyer("Autres", "Zoé")
  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz", { coche: true }, autre.jeton)).status, 404)
  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz", { coche: "oui" }, f.jeton)).status, 400)
})

test("personal items are added, ticked and removed by anyone in the household", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  await call("GET", "/semaines/2026-W46", undefined, f.jeton)
  const a = await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: " pain " }, sam.jeton)
  assert.deepEqual([a.status, a.body], [201, { id: a.body.id, nom: "pain", par: "Sam", coche: false, rayon: null }])
  const p = await call("PATCH", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, { coche: true }, f.jeton)
  assert.deepEqual([p.status, p.body], [200, { id: a.body.id, nom: "pain", par: "Sam", coche: true, rayon: null }])
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.ajouts, [p.body])

  const champi = await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "Champignons de Paris 400 g (raclette)" }, f.jeton)
  assert.equal(champi.body.rayon, "Fruits et légumes")
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.ajouts.map((x: any) => x.rayon), [null, "Fruits et légumes"])
  await call("DELETE", `/semaines/2026-W46/courses/ajouts/${champi.body.id}`, undefined, f.jeton)

  const autre = await newFoyer("Autres", "Zoé")
  await call("GET", "/semaines/2026-W46", undefined, autre.jeton)
  assert.equal((await call("PATCH", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, { coche: false }, autre.jeton)).status, 404)
  assert.equal((await call("DELETE", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, undefined, autre.jeton)).status, 404)
  assert.equal((await call("DELETE", "/semaines/2026-W46/courses/ajouts/pas-un-uuid", undefined, f.jeton)).status, 404)
  assert.equal((await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "" }, f.jeton)).status, 400)
  assert.equal((await call("DELETE", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, undefined, f.jeton)).status, 204)
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, sam.jeton)).body.ajouts, [])
})

test("a pantry line priced as a whole item can be put on the list and in its total; water is never bought; leftovers come with a storage tip", async () => {
  const f = await newFoyer()
  const ingredients = [...recette("x", "x").ingredients, { nom: "eau", qte: 500, unite: "ml" }, { nom: "cumin", qte: 1, unite: "cs" }]
  const r = (await call("POST", "/recettes", recette("Placard", "levantine", { portions: 2, ingredients }), f.jeton)).body
  await call("PUT", `/semaines/2026-W47/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.deepEqual((await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body.restes, [])
  await call("POST", "/semaines/2026-W47/plan", {}, f.jeton)
  let week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.ok(![...week.rapport.courses, ...week.rapport.placard].some((x: any) => x.nom === "eau"))
  const huile = week.rapport.placard.find((x: any) => x.nom === "huile d'olive")
  assert.ok(huile.cout > 0 && huile.achat && huile.acheter === false)
  assert.equal(week.rapport.placard.find((x: any) => x.nom === "cumin").quantite, "6 g (~1 cs)")
  assert.equal(week.total_courses, week.rapport.paid)
  assert.ok(week.restes.length > 0 && week.restes.every((x: any) => x.nom && x.quantite && x.conseil))
  assert.deepEqual(week.restes, week.rapport.restes)

  const put = await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: false, acheter: true }, f.jeton)
  assert.deepEqual(put.body, { nom: "huile d'olive", coche: false, acheter: true, achat: null, par: "Alex" })
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.equal(week.rapport.placard.find((x: any) => x.nom === "huile d'olive").acheter, true)
  assert.equal(week.total_courses, Math.round((week.rapport.paid + huile.cout) * 100) / 100)
  assert.deepEqual(week.cochees, [])
  // achetée : cochée, et toujours à acheter
  await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: true, achat: huile.achat }, f.jeton)
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.deepEqual(week.cochees, [{ nom: "huile d'olive", achat: huile.achat, par: "Alex", acheter: true, a_jour: true }])
  await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: false, acheter: false }, f.jeton)
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.deepEqual([week.cochees, week.rapport.placard.find((x: any) => x.nom === "huile d'olive").acheter, week.total_courses], [[], false, week.rapport.paid])
})

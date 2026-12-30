import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { auCatalogue, call, newFoyer, PROFIL, rawDb, recette } from "./fixtures.ts"

const S = "/semaines/2026-W45"
const ou = (w: any, id: string) => w.menu.plats.filter((p: any) => p.id === id).flatMap((p: any) => p.jours.map((j: number, k: number) => `${j} ${p.repas[k]}`))

const foyer = async (noms: string[], over: Record<string, unknown> = {}) => {
  const f = await newFoyer()
  const ids: string[] = []
  for (const [i, nom] of noms.entries()) ids.push((await call("POST", "/recettes", recette(nom, ["levantine", "turque", "grecque"][i], over), f.jeton)).body.id)
  const portions = (id: string, n: number) => call("PUT", `${S}/recettes/${id}`, { portions: n }, f.jeton)
  const valider = async () => (await call("POST", `${S}/plan`, {}, f.jeton)).body
  const remplir = async (repas: string, par: string) => {
    const r = await call("POST", `${S}/plan/repas/${repas}`, { par }, f.jeton)
    assert.equal(r.status, 200, JSON.stringify(r.body))
    return r.body
  }
  return { f, ids, portions, valider, remplir }
}

test("a meal is not filled while other choices wait to be validated: they would be lost", async () => {
  const { f, ids: [a, b, c], portions, valider, remplir } = await foyer(["Plat A", "Plat B", "Plat C"])
  await portions(a, 4)
  await valider()
  await portions(c, 3)
  const refus = await call("POST", `${S}/plan/repas/5/soir`, { par: b }, f.jeton)
  assert.deepEqual([refus.status, refus.body.erreurs], [409, ["des choix attendent d'être validés cette semaine : valide-les d'abord"]])
  assert.equal((await call("GET", `${S}/plan/repas/5/soir`, undefined, f.jeton)).status, 409)
  await valider()
  await remplir("5/soir", b)
  assert.equal((await valider()).inchange, true)
})

test("replacing a dish while other choices wait keeps them waiting", async () => {
  const { f, ids: [a, b, c], portions, valider } = await foyer(["Plat A", "Plat B", "Plat C"])
  await portions(a, 4)
  await portions(b, 3)
  await valider()
  await portions(a, 6)
  assert.equal((await call("PUT", `${S}/plan/plats/${b}`, { par: c }, f.jeton)).status, 200)
  const apres = await valider()
  assert.deepEqual([apres.inchange, apres.menu.plats.map((p: any) => [p.nom, p.portions])], [false, [["Plat A", 6], ["Plat C", 3]]])
})

test("moving one filled dish to a later evening leaves the other filled meals alone", async () => {
  const { f, ids: [a, b, c], portions, valider, remplir } = await foyer(["Plat A", "Plat B", "Plat C"])
  await portions(a, 4)
  await valider()
  await remplir("4/soir", b)
  await remplir("5/soir", c)
  await call("PUT", `${S}/recettes/${b}`, { portions: 1, jour: 5 }, f.jeton)
  assert.deepEqual(ou(await valider(), c), ["5 soir"])
})

test("several filled meals each keep their dish, whatever the other portions become or when the profile changes", async () => {
  const { f, ids: [a, b, c], portions, valider, remplir } = await foyer(["Plat A", "Plat B", "Plat C"])
  await portions(a, 4)
  await valider()
  await remplir("3/midi", b)
  await remplir("5/soir", c)
  await portions(a, 5)
  const plus = await valider()
  assert.deepEqual([ou(plus, b), ou(plus, c), ou(plus, a).length], [["3 midi"], ["5 soir"], 5])
  await portions(a, 0)
  await call("PUT", `/membres/${f.membre.id}`, { profil: { micro_ondes: false } }, f.jeton)
  const seuls = await valider()
  assert.deepEqual([ou(seuls, b), ou(seuls, c)], [["3 midi"], ["5 soir"]])
})

test("a dish filling the one missing portion of a shared meal stays with who had none", async () => {
  const { f, ids: [a, b], portions, valider, remplir } = await foyer(["Plat A", "Plat B"])
  await call("POST", "/membres", { nom: "Sam", profil: PROFIL }, f.jeton)
  await portions(a, 7)
  const vide = (await valider()).menu.non_couverts[0]
  assert.equal(vide.mangeurs.length, 1)
  await remplir(`${vide.jour}/${vide.moment}`, b)
  await portions(a, 5)
  assert.deepEqual(ou(await valider(), b), [`${vide.jour} ${vide.moment}`])
})

test("the summary read before validating shows the very week that is then validated", async () => {
  const { f, ids: [a, b], portions, valider, remplir } = await foyer(["Plat A", "Plat B"])
  await call("POST", "/membres", { nom: "Sam", profil: PROFIL }, f.jeton)
  await portions(a, 7)
  const vide = (await valider()).menu.non_couverts[0]
  await remplir(`${vide.jour}/${vide.moment}`, b)
  for (const n of [5, 11, 7]) {
    const avant = (await portions(a, n)).body.apercu.couverts.manquants
    const apres = (await valider()).menu.non_couverts
    assert.deepEqual(avant.map((x: any) => [x.jour, x.moment, x.noms.length]), apres.map((x: any) => [x.jour, x.moment, x.mangeurs.length]))
  }
})

test("replacing a dish of the validated plan only offers what the plan then accepts", async () => {
  for (const [i, c] of ["indienne", "persane"].entries()) await auCatalogue(recette(`Fragile ${i}`, c, { congelable: false, frigo_jours: 3 }))
  await auCatalogue(recette("Se congèle", "japonaise"))
  const { f, ids: [a, b], portions, valider, remplir } = await foyer(["Plat A", "Plat B"])
  await portions(a, 4)
  await valider()
  await remplir("5/soir", b)
  const offertes = (await call("GET", `${S}/plan/plats/${b}`, undefined, f.jeton)).body
  assert.ok(offertes.length > 0 && offertes.every((r: any) => !r.nom.startsWith("Fragile")))
  for (const r of offertes) {
    assert.equal((await call("PUT", `${S}/plan/plats/${b}`, { par: r.id }, f.jeton)).status, 200)
    assert.equal((await call("PUT", `${S}/plan/plats/${r.id}`, { par: b }, f.jeton)).status, 200)
  }
})

test("validated again mid-week, a filled dish already eaten is not served twice nor moves the next one", async () => {
  let maintenant = new Date("2026-11-03T08:00:00Z")
  const appli = createApp({ now: () => maintenant, db: rawDb, data: loadData(new URL("..", import.meta.url)) })
  const { f, ids: [a, b, c], portions, valider } = await foyer(["Plat A", "Plat B", "Plat C"])
  const req = async (method: string, path: string, body: unknown) =>
    (await appli.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${f.jeton}` }, body: JSON.stringify(body) })).json()
  await portions(a, 4)
  await valider()
  await req("POST", `${S}/plan/repas/3/soir`, { par: b })
  await req("POST", `${S}/plan/repas/5/midi`, { par: c })
  maintenant = new Date("2026-11-05T08:00:00Z")
  await portions(a, 5)
  const apres = await req("POST", `${S}/plan`, {})
  assert.deepEqual([ou(apres, b), ou(apres, c)], [["3 soir"], ["5 midi"]])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { relier } from "./comptes.ts"
import { call, newFoyer, rawDb } from "./fixtures.ts"

const DATES = { debut: { jour: "2026-10-07", moment: "soir" }, fin: { jour: "2026-10-09", moment: "midi" } }
const espaces = async (jeton: string) => (await call("GET", "/moi/espaces", undefined, jeton)).body.espaces.map((e: any) => e.nom)
const membres = async (jeton: string) => (await call("GET", "/moi", undefined, jeton)).body.membres
const objectif = async (jeton: string, s = "2026-W41") => (await call("GET", `/semaines/${s}`, undefined, jeton)).body.objectif

async function famille() {
  const f = await newFoyer("Maison", "Alex")
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  const lina = (await call("POST", "/membres", { nom: "Lina", profil: { allergenes: ["arachides"] } }, f.jeton)).body
  return { f, sam, lina }
}

test("the trip's code opens the trip only, even by claiming someone's profile, whose allergies stay", async () => {
  const { f, sam, lina } = await famille()
  const t = (await call("POST", "/moi/sejours", { nom: "Le chalet", ...DATES }, f.jeton)).body
  for (const nom of ["Alex", "Sam", "Lina"]) {
    const vise = (await call("POST", "/foyers/personnes", { code: t.foyer.code })).body.membres.find((m: any) => m.nom === nom)
    const intrus = (await call("POST", "/foyers/rejoindre", { code: t.foyer.code, membre: vise.id })).body
    assert.deepEqual(await espaces(intrus.jeton), [])
    assert.equal((await call("POST", `/moi/espaces/${f.foyer.id}`, undefined, intrus.jeton)).status, 404)
    assert.deepEqual((await call("GET", "/foyer/sejour", undefined, intrus.jeton)).body.maison, [])
    const effacer = await call("PUT", `/membres/${vise.id}`, { profil: { allergenes: [] } }, intrus.jeton)
    assert.equal(effacer.status, nom === "Lina" ? 409 : 200)
  }
  // la fiche réclamée suit toujours la maison : absences et allergies
  const [avant, apres] = [await objectif(f.jeton), (await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides", "lait"] } }, f.jeton)).status]
  assert.deepEqual([avant, apres], [18, 200])
  const nouveau = (await call("POST", "/foyers/rejoindre", { code: t.foyer.code, nom: "Témoin" })).body
  assert.deepEqual((await membres(nouveau.jeton)).find((m: any) => m.nom === "Lina").profil.allergenes, ["arachides", "lait"])
  assert.deepEqual([await espaces(f.jeton), await espaces(sam.jeton)], [[], []])
})

test("claiming a profile disconnects the previous phone's assistant", async () => {
  const { f, sam } = await famille()
  await rawDb.query("insert into oauth_clients (id, nom, redirect_uris) values ('c1', 'test', '[]')")
  await rawDb.query("insert into jetons_assistant (hash, type, client_id, membre_id, expire) values ('h1', 'acces', 'c1', $1, now() + interval '1 day')", [sam.membre.id])
  await call("POST", "/foyers/rejoindre", { code: f.foyer.code, membre: sam.membre.id })
  assert.deepEqual(await rawDb.query("select 1 from jetons_assistant where hash = 'h1'"), [])
})

test("a linked household without dates keeps working as before, then takes dates and says who is who", async () => {
  const { f, sam, lina } = await famille()
  const autre = await newFoyer("Les pins", "Alex")
  await relier(rawDb, f.membre.id, autre.membre.id)
  const samLa = (await call("POST", "/membres", { nom: "Sam", profil: { allergenes: ["soja"] } }, autre.jeton)).body
  const linaLa = (await call("POST", "/membres", { nom: "Lina" }, autre.jeton)).body
  assert.deepEqual([await objectif(f.jeton), await objectif(autre.jeton)], [30, 30])
  const vue = (await call("GET", "/moi/espaces", undefined, f.jeton)).body
  assert.deepEqual([vue.espaces[0].sejour, vue.applique], [null, f.foyer.id])

  const qui = (await call("GET", "/foyer/sejour", undefined, autre.jeton)).body
  assert.deepEqual([qui.sejour, qui.maison.map((p: any) => [p.nom, p.foyer])], [null, [["Alex", "Maison"], ["Sam", "Maison"], ["Lina", "Maison"]]])
  const etranger = await newFoyer("Voisins", "Zoé")
  assert.equal((await call("PUT", "/foyer/sejour", { ...DATES, personnes: [{ membre: linaLa.id, source: etranger.membre.id }] }, autre.jeton)).status, 404)
  const personnes = [{ membre: samLa.id, source: sam.membre.id }, { membre: linaLa.id, source: lina.id }]
  assert.equal((await call("PUT", "/foyer/sejour", { ...DATES, personnes }, autre.jeton)).status, 200)
  assert.deepEqual((await membres(autre.jeton)).map((m: any) => [m.nom, m.profil.allergenes]), [["Alex", []], ["Sam", ["soja"]], ["Lina", ["arachides"]]])
  // quatre repas de moins pour chacun, à la maison ; et l'associer n'ouvre rien à qui tient la fiche
  assert.equal(await objectif(f.jeton), 18)
  assert.deepEqual(await espaces(sam.jeton), [])
  // sa seule maison ne devient pas un séjour
  assert.equal((await call("PUT", "/foyer/sejour", DATES, etranger.jeton)).status, 409)
})

test("a guest with their own home links both profiles by holding both tokens: allergies come, meals at home drop", async () => {
  const { f } = await famille()
  const t = (await call("POST", "/moi/sejours", { nom: "Le chalet", ...DATES }, f.jeton)).body
  const zoe = await newFoyer("Chez Zoé", "Zoé")
  await call("PUT", `/membres/${zoe.membre.id}`, { profil: { allergenes: ["crustaces"] } }, zoe.jeton)
  const la = (await call("POST", "/foyers/rejoindre", { code: t.foyer.code, nom: "Zoé" })).body
  assert.equal((await call("POST", "/moi/espaces/relier", { jeton: "faux" }, la.jeton)).status, 404)
  assert.equal((await call("POST", "/moi/espaces/relier", { jeton: t.jeton }, la.jeton)).status, 409)
  const r = await call("POST", "/moi/espaces/relier", { jeton: zoe.jeton }, la.jeton)
  assert.deepEqual([r.status, r.body.espaces.map((e: any) => e.nom)], [200, ["Chez Zoé"]])
  assert.deepEqual((await membres(t.jeton)).find((m: any) => m.nom === "Zoé").profil.allergenes, ["crustaces"])
  assert.equal(await objectif(zoe.jeton), 6)
  // les autres du séjour n'atteignent toujours pas la maison de Zoé
  assert.deepEqual(await espaces(t.jeton), ["Maison"])
})

test("deleting the trip or leaving it brings people back to the home's meals, and deleting the home keeps the trip's allergies", async () => {
  const { f, sam } = await famille()
  const t = (await call("POST", "/moi/sejours", { nom: "Le chalet", ...DATES }, f.jeton)).body
  const samLa = (await call("POST", `/moi/espaces/${t.foyer.id}`, undefined, sam.jeton)).body
  assert.equal((await call("DELETE", `/membres/${samLa.membre.id}`, undefined, samLa.jeton)).status, 204)
  assert.equal(await objectif(f.jeton), 22)
  assert.equal((await call("DELETE", "/foyer", undefined, f.jeton)).status, 204)
  assert.deepEqual((await membres(t.jeton)).map((m: any) => [m.nom, m.suit, m.profil.allergenes]), [["Alex", false, []], ["Lina", false, ["arachides"]]])
  const f2 = await famille()
  const t2 = (await call("POST", "/moi/sejours", { nom: "La mer", ...DATES }, f2.f.jeton)).body
  assert.equal((await call("DELETE", "/foyer", undefined, t2.jeton)).status, 204)
  assert.equal(await objectif(f2.f.jeton), 30)
})

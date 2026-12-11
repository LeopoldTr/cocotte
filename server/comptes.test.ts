import { test } from "node:test"
import assert from "node:assert/strict"
import { relier } from "./comptes.ts"
import { call, newFoyer, rawDb } from "./fixtures.ts"

const espaces = async (jeton: string) => (await call("GET", "/moi/espaces", undefined, jeton)).body.espaces.map((e: { nom: string }) => e.nom)

test("a household created from the app belongs to the same person, who gets a token for it on another phone", async () => {
  const famille = await newFoyer("Famille", "Léopold")
  assert.deepEqual(await espaces(famille.jeton), [])
  const arcs = await call("POST", "/moi/espaces", { nom: "Les Arcs" }, famille.jeton)
  assert.equal(arcs.status, 201)
  assert.deepEqual([arcs.body.foyer.nom, arcs.body.membre.nom], ["Les Arcs", "Léopold"])
  assert.match(arcs.body.foyer.code, /^[A-Z2-9]{8}$/)
  assert.deepEqual(await espaces(famille.jeton), ["Les Arcs"])
  assert.deepEqual(await espaces(arcs.body.jeton), ["Famille"])

  // le téléphone de la famille prend la fiche des Arcs : celui qui la tenait est déconnecté, chaque appel la reprend sans doublon
  const r = await call("POST", `/moi/espaces/${arcs.body.foyer.id}`, undefined, famille.jeton)
  assert.equal(r.status, 200)
  assert.deepEqual([r.body.foyer.id, r.body.membre.id], [arcs.body.foyer.id, arcs.body.membre.id])
  assert.equal((await call("GET", "/moi", undefined, arcs.body.jeton)).status, 401)
  assert.equal((await call("GET", "/moi", undefined, r.body.jeton)).body.membre.id, arcs.body.membre.id)
  const encore = await call("POST", `/moi/espaces/${arcs.body.foyer.id}`, undefined, famille.jeton)
  assert.equal((await call("GET", "/moi", undefined, r.body.jeton)).status, 401)
  assert.deepEqual(await rawDb.query("select count(*)::int as n from membres where foyer_id = $1", [arcs.body.foyer.id]), [{ n: 1 }])
  assert.equal((await call("GET", "/moi", undefined, encore.body.jeton)).status, 200)
})

test("a phone never gets a token in a household where its person has no record", async () => {
  const famille = await newFoyer("Famille", "Léopold")
  const autre = await newFoyer("Voisins", "Zoé")
  const invite = (await call("POST", "/foyers/rejoindre", { code: autre.foyer.code, nom: "Léopold" })).body
  for (const id of [autre.foyer.id, famille.foyer.id, "pas-un-uuid"]) {
    const r = await call("POST", `/moi/espaces/${id}`, undefined, famille.jeton)
    assert.deepEqual([r.status, r.body.erreurs], [404, ["foyer introuvable"]])
  }
  assert.equal((await call("GET", "/moi", undefined, invite.jeton)).status, 200)
  assert.equal((await call("POST", `/moi/espaces/${autre.foyer.id}`, undefined, "faux")).status, 401)
})

test("an administrator links an existing record to the person, and an invitation code never opens the other households", async () => {
  const famille = await newFoyer("Famille", "Léopold")
  const arcs = await newFoyer("Les Arcs", "Léopold")
  await relier(rawDb, arcs.membre.id, famille.membre.id)
  assert.deepEqual(await espaces(famille.jeton), ["Les Arcs"])
  // relier deux fois, ou une troisième fiche, garde un seul compte
  const chalet = await newFoyer("Chalet", "Léopold")
  await relier(rawDb, chalet.membre.id, arcs.membre.id)
  await relier(rawDb, famille.membre.id, chalet.membre.id)
  assert.deepEqual(await espaces(famille.jeton), ["Les Arcs", "Chalet"])
  await assert.rejects(relier(rawDb, famille.membre.id, famille.membre.id), /foyers différents/)
  const sam = (await call("POST", "/membres", { nom: "Sam" }, famille.jeton)).body
  await assert.rejects(relier(rawDb, famille.membre.id, sam.id), /foyers différents/)

  // quelqu'un qui réclame la fiche des Arcs avec le code des Arcs n'atteint ni la famille ni le chalet
  const intrus = (await call("POST", "/foyers/rejoindre", { code: arcs.foyer.code, membre: arcs.membre.id })).body
  assert.deepEqual(await espaces(intrus.jeton), [])
  assert.equal((await call("POST", `/moi/espaces/${famille.foyer.id}`, undefined, intrus.jeton)).status, 404)
  assert.deepEqual(await espaces(famille.jeton), ["Chalet"])
})

test("leaving or deleting a household takes it out of the person's other households, and logging out keeps the link", async () => {
  const famille = await newFoyer("Famille", "Léopold")
  const arcs = (await call("POST", "/moi/espaces", { nom: "Les Arcs", membre: "Léo" }, famille.jeton)).body
  const chalet = (await call("POST", "/moi/espaces", { nom: "Chalet" }, famille.jeton)).body
  assert.equal(arcs.membre.nom, "Léo")
  assert.equal((await call("POST", "/moi/deconnexion", undefined, arcs.jeton)).status, 204)
  assert.deepEqual(await espaces(famille.jeton), ["Les Arcs", "Chalet"])

  assert.equal((await call("DELETE", `/membres/${chalet.membre.id}`, undefined, chalet.jeton)).status, 204)
  assert.deepEqual(await espaces(famille.jeton), ["Les Arcs"])
  assert.equal((await call("POST", `/moi/espaces/${chalet.foyer.id}`, undefined, famille.jeton)).status, 404)

  const arcsJeton = (await call("POST", `/moi/espaces/${arcs.foyer.id}`, undefined, famille.jeton)).body.jeton
  assert.equal((await call("DELETE", "/foyer", undefined, arcsJeton)).status, 204)
  assert.deepEqual(await espaces(famille.jeton), [])
})

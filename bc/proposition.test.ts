import { test } from "node:test"
import assert from "node:assert/strict"
import { classer, composer, varier } from "./proposition.ts"
import type { Candidat } from "./proposition.ts"

const c = (id: string, over: Partial<Candidat> = {}): Candidat => ({ id, cuisine: id, avis_foyer: null, top: false, bof: false, passee: false, catalogue: true, deja_cuisinee: true, ...over })

test("household favourites come first, then the catalogue, and disliked recipes never", () => {
  const ordre = classer([c("cat"), c("perso", { catalogue: false }), c("convaincre", { avis_foyer: "a_convaincre" }), c("match", { avis_foyer: "match" }), c("bof", { bof: true, avis_foyer: "match" }), c("passee", { passee: true }), c("top", { top: true })])
  assert.deepEqual(ordre.map((x) => x.id), ["match", "convaincre", "top", "cat", "perso"])
})

test("a liked recipe never cooked yet passes every dish the household already knows", () => {
  const ordre = classer([c("top", { top: true }), c("match", { avis_foyer: "match" }), c("convaincre", { avis_foyer: "a_convaincre", deja_cuisinee: false }), c("neuve", { deja_cuisinee: false })])
  assert.deepEqual(ordre.map((x) => x.id), ["convaincre", "match", "top", "neuve"])
})

test("a dish someone would rather avoid comes after every other, unless somebody at home liked it", () => {
  const ordre = classer([c("evitee", { evitee: true }), c("top evitee", { evitee: true, top: true }), c("cat"), c("aimee", { evitee: true, avis_foyer: "match" })])
  assert.deepEqual(ordre.map((x) => x.id), ["aimee", "cat", "top evitee", "evitee"])
  assert.deepEqual(classer([c("evitee", { evitee: true }), c("cat")], (id) => (id === "evitee" ? 1 : 0.4)).map((x) => x.id), ["cat", "evitee"])
})

test("the proposed dishes vary their cuisines before repeating one", () => {
  const cs = [c("a", { cuisine: "turque" }), c("b", { cuisine: "turque" }), c("c", { cuisine: "indienne" })]
  assert.deepEqual(varier(cs, 2).map((x) => x.id), ["a", "c"])
  assert.deepEqual(varier(cs, 3).map((x) => x.id), ["a", "c", "b"])
})

test("with a craving, its rank leads: a strongly matching catalogue recipe passes a favourite that doesn't match, an unscored catalogue one counts as average", () => {
  const rangs: Record<string, number> = { match: 0.2, cat: 0.95, autre: 0.1 }
  const ordre = classer([c("autre"), c("cat"), c("match", { avis_foyer: "match" }), c("inconnue")], (id) => rangs[id])
  assert.deepEqual(ordre.map((x) => x.id), ["cat", "match", "inconnue", "autre"])
  // à rang d'envie égal, le favori reste devant
  assert.deepEqual(classer([c("cat"), c("match", { avis_foyer: "match" })], () => 0.5).map((x) => x.id), ["match", "cat"])
})

test("a week's due roles are filled first, in the order received, then the other dishes vary their cuisines", () => {
  const cs = [c("a", { cuisine: "turque" }), c("b", { cuisine: "turque" }), c("boite1", { cuisine: "turque" }), c("d", { cuisine: "indienne" }), c("boite2", { cuisine: "coréenne" })]
  const boite = { id: "boite", n: 2, convient: (x: Candidat) => x.id.startsWith("boite") }
  const { plats, role } = composer(cs, 4, [boite])
  assert.deepEqual(plats.map((x) => x.id), ["boite1", "boite2", "d", "a"])
  assert.deepEqual(role, { boite1: "boite", boite2: "boite" })
  // jamais plus de plats que demandé, même pour un rôle
  assert.deepEqual(composer(cs, 1, [boite]).plats.map((x) => x.id), ["boite1"])
})

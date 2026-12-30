import { dejaCuits } from "./cuits.ts"
import { test } from "node:test"
import assert from "node:assert/strict"
import { suffit } from "./courses.ts"
import { echanger } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { dateDeCuisson } from "./jour-de-cuisson.ts"
import { catalog, menu, plat } from "./fixtures.ts"
import { remplacerPlat } from "./remplacement.ts"
import { reprendre } from "./reprise.ts"
import type { Menu, Moment, Plat, Step } from "./types.ts"

const ab = ["a", "b"]
// chaque lettre est un repas de lundi midi à la suite : « ABAB » sert A lundi et mardi midi
const semaine = (lettres: string, session: Step[] = []): Menu => {
  const plats = [...new Set(lettres.replace(/-/g, ""))].map((id): Plat => {
    const i = [...lettres].flatMap((x, k) => (x === id ? [k] : []))
    return plat({ id, nom: id, portions: i.length * 2, jours: i.map((k) => Math.floor(k / 2) + 1), repas: i.map((k): Moment => (k % 2 ? "soir" : "midi")), parts: i.map(() => 2), mangeurs: i.map(() => ab) })
  })
  const vides = [...lettres].flatMap((x, k) => (x === "-" ? [{ jour: Math.floor(k / 2) + 1, moment: (k % 2 ? "soir" : "midi") as Moment, mangeurs: ab }] : []))
  return menu({ plats, session, non_couverts: vides })
}
const lire = (m: Menu, n: number) =>
  Array.from({ length: n }, (_, k) => m.plats.find((p) => p.jours.some((j, i) => j === Math.floor(k / 2) + 1 && p.repas?.[i] === (k % 2 ? "soir" : "midi")))?.id ?? "-").join("")
const repas = (k: number): Repas => ({ jour: Math.floor(k / 2) + 1, moment: k % 2 ? "soir" : "midi" })
const echange = (m: Menu, a: number, b: number) => echanger(m, repas(a), repas(b), catalog).menu
const oui = () => true

test("a swapped meal keeps its dish when the plan is made again, whatever the new plan serves there", () => {
  const avant = echange(semaine("ABAB"), 0, 3)
  assert.equal(lire(avant, 4), "BBAA")
  // le même plan, un repas de plus : l'échange est remis
  assert.equal(lire(reprendre(avant, semaine("ABABA"), oui, 0), 5), "BBAAA")
  // le nouveau plan sert déjà les plats voulus : rien ne bouge
  assert.equal(lire(reprendre(avant, semaine("BBAA"), oui, 0), 4), "BBAA")
  // replanifié deux fois, l'échange tient encore
  assert.equal(lire(reprendre(reprendre(avant, semaine("ABABA"), oui, 0), semaine("ABABAB"), oui, 0), 6), "BBAAAB")
})

test("a week never swapped follows the new plan, and a dish that left or would no longer hold leaves its meal to it", () => {
  assert.equal(lire(reprendre(semaine("ABAB"), semaine("BABA"), oui, 0), 4), "BABA")
  assert.equal(lire(reprendre(null, semaine("AB"), oui, 0), 2), "AB")
  const avant = echange(semaine("ABAB"), 0, 3)
  assert.equal(lire(reprendre(avant, semaine("ACAC"), oui, 0), 4), "ACCA")
  assert.equal(lire(reprendre(avant, semaine("ABABA"), () => false, 0), 5), "ABABA")
})

test("a meal freed for an evening out stays free", () => {
  const avant = echange(semaine("ABA-"), 1, 3)
  assert.equal(lire(avant, 4), "A-AB")
  assert.equal(lire(reprendre(avant, semaine("ABA-"), oui, 0), 4), "A-AB")
})

test("a ticked step keeps its tick, who and when; the same text in another recipe, or a rewritten step, does not get it", () => {
  const etape = (id: string, texte: string, fait = false): Step => ({ texte, min: 5, pour: [id], fait, ...(fait ? { par: "Alex", le: "2026-09-27T12:00:00Z" } : {}) })
  const avant = semaine("AB", [etape("A", "Mélanger", true), etape("A", "Mélanger"), etape("A", "Cuire", true), etape("B", "Mélanger")])
  const apres = semaine("BA", [etape("B", "Mélanger"), etape("A", "Mélanger"), etape("A", "Mélanger"), etape("A", "Cuire 10 min")])
  assert.deepEqual(reprendre(avant, apres, oui, 0).session, [etape("B", "Mélanger"), etape("A", "Mélanger", true), etape("A", "Mélanger"), etape("A", "Cuire 10 min")])
})

test("what was bought still covers a smaller need, never a larger one or another packaging", () => {
  assert.ok(suffit("1000 g", "500 g"))
  assert.ok(suffit("2 boîtes de 400 g (265 g égouttés)", "1 boîte de 400 g (265 g égouttés)"))
  assert.ok(suffit("450 g (~3 pièces)", "300 g (~2 pièces)"))
  assert.ok(suffit("2 ½ pièces (~375 g)", "2 ¼ pièces (~340 g)"))
  assert.ok(suffit("1 pièce", "½ pièce"))
  assert.ok(suffit("3 × 250 g", "2 × 250 g"))
  assert.ok(!suffit("500 g", "1000 g"))
  assert.ok(!suffit("2 ¼ pièces", "2 ½ pièces"))
  assert.ok(!suffit("3 × 250 g", "2 × 500 g"))
  assert.ok(!suffit("3 pièces", "2 boîtes de 400 g"))
  assert.ok(!suffit("à la demande", "1 pièce"))
})

test("replanned midway, only the dishes already started keep their real cooking day", () => {
  const cuit = (fait: boolean) => semaine("AB", [{ texte: "Cuire", min: 5, pour: ["A"], fait }])
  const mercredi = { ...semaine("--AB"), premier_repas: repas(2) }
  const jours = (m: Menu) => m.plats.map((p) => [p.id, dateDeCuisson(m, p).toISOString().slice(0, 10)])
  const [session, ici] = [dateDeCuisson(cuit(true), {}), dateDeCuisson(mercredi, {})].map((d) => d.toISOString().slice(0, 10))
  assert.notEqual(session, ici)
  const refait = dejaCuits(cuit(true), mercredi, 0)
  assert.deepEqual(jours(refait), [["A", session], ["B", ici]])
  // refait encore : le jour de cuisson ne bouge plus
  assert.deepEqual(jours(dejaCuits({ ...refait, session: cuit(true).session }, { ...semaine("---AB"), premier_repas: repas(3) }, 0))[0], ["A", session])
  assert.deepEqual(jours(dejaCuits(cuit(false), mercredi, -1)), [["A", ici], ["B", ici]])
  // rien de coché : le plat mangé et celui cuisiné avec lui le sont déjà, pas un plat d'un autre soir
  const sans = { ...cuit(false), plats: cuit(false).plats.map((p) => ({ ...p, parts: p.jours.map(() => 1), mangeurs: p.jours.map(() => ["x"]) })) }
  assert.deepEqual(jours(dejaCuits(sans, mercredi, 1)), [["A", session], ["B", session]])
  const soir = { ...sans, plats: sans.plats.map((p) => (p.id === "B" ? { ...p, jour_cuisson: 4 } : p)) }
  assert.deepEqual(jours(dejaCuits(soir, mercredi, 1)), [["A", session], ["B", ici]])
})

test("the meal of a dish removed from the plan is served again by the next one", () => {
  const avant = remplacerPlat(echange(semaine("ABAB"), 0, 3), "B", null).menu
  assert.equal(lire(avant, 4), "--AA")
  assert.equal(lire(reprendre(avant, semaine("AAA-"), oui, 0), 4), "AAA-")
})

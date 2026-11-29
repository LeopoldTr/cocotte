import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import { dishCo2, menuCo2, niveauCo2 } from "./co2.ts"
import { reel } from "./fixtures.ts"
import type { Menu, Plat } from "./types.ts"

const co2: Record<string, number> = JSON.parse(readFileSync(new URL("../data/co2.json", import.meta.url), "utf8"))
const d = { catalog: reel, co2 }
const plat = (id: string, portions: number, ingredients: Plat["ingredients"]): Plat => ({ id, nom: id, cuisine: "française", portions, jours: [1], frigo_jours: 3, congelable: false, ingredients })

test("chaque article du catalogue a une empreinte carbone, directe ou par l'article Agribalyse le plus proche", () => {
  assert.deepEqual(Object.entries(reel).filter(([, it]) => co2[it.co2_ciqual ?? it.ciqual ?? ""] === undefined).map(([k]) => k), [])
})

test("le CO2 d'une portion suit les grammes de chaque ingrédient ; la semaine pèse chaque plat par ses portions", () => {
  const boeuf = plat("boeuf", 4, [{ nom: "bœuf à bourguignon", qte: 600, unite: "g" }])
  const lentilles = plat("lentilles", 4, [{ nom: "lentilles vertes", qte: 300, unite: "g" }])
  const m: Menu = { semaine: "2026-W45", params: { portions: 8, plats: 2, budget: 50 }, plats: [boeuf, lentilles] }
  const kgBoeuf = (0.6 * co2[reel["bœuf à bourguignon"].ciqual!]) / 4
  assert.equal(dishCo2(m, boeuf, d).kg, kgBoeuf)
  assert.ok(dishCo2(m, lentilles, d).kg < 0.2)
  assert.equal(menuCo2(m, d), (kgBoeuf + dishCo2(m, lentilles, d).kg) / 2)
  assert.deepEqual(dishCo2(m, plat("x", 1, [{ nom: "inconnu", qte: 1, unite: "g" }]), { catalog: { inconnu: { ...reel["sel"] } }, co2: {} }).missing, ["inconnu"])
})

test("le niveau se lit face aux repas types", () => {
  const s = { faible: 0.9, eleve: 2 }
  assert.deepEqual([niveauCo2(0.5, s), niveauCo2(0.9, s), niveauCo2(1.5, s), niveauCo2(4, s)], ["faible", "faible", "moyen", "eleve"])
})

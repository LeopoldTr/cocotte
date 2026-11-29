import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { catalog, ciqual, data, food, menu, plat } from "./fixtures.ts"
import { enClair } from "./problemes.ts"

test("nutrition per portion counts every gram, spoons included", () => {
  // (260 × 100 + 160 × 350 + 400 × 20) / 100 / 2 = 450 kcal ; + 2 cs d'huile = 30 g × 900 / 100 / 2 = 135
  assert.match(check(menu(), data()).out, /Dinde au riz : 450 kcal/)
  const oily = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "huile d'olive", qte: 2, unite: "cs" }] })] })
  const r = check(oily, data())
  assert.match(r.out, /Dinde au riz : 585 kcal/)
  // lipides : (260 × 2 + 160 × 1 + 400 × 0,2 + 30 × 100) / 100 / 2 = 18,8 g → sous le seuil de 30
  assert.match(r.out, /L 18,8 g/)
  assert.deepEqual(r.warnings.map(enClair).filter((w) => w.startsWith("[nutrition]") && w.includes("lipides")), [])
})

test("nutrition warnings: thresholds and missing ciqual codes", () => {
  const fatty = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "huile d'olive", qte: 6, unite: "cs" }] })] })
  assert.equal(check(fatty, data()).warnings.map(enClair).filter((w) => w.startsWith("[nutrition]") && w.includes("lipides")).length, 1)
  const onion = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "oignon", qte: 1, unite: "piece" }] })] })
  assert.equal(check(onion, data()).warnings.map(enClair).filter((w) => w.startsWith("[nutrition]") && w.includes("oignon")).length, 1)
})

test("daily nutrition sums one portion per meal of the day", () => {
  const m = menu({ params: { portions: 4, plats: 1, budget: 100 }, plats: [plat({ portions: 4, jours: [1, 1], repas: ["midi", "soir"] })] })
  // chaque portion = (260 × 100 + 160 × 350 + 400 × 20) / 100 / 4 = 225 kcal ; lundi = midi + soir = 450
  assert.match(check(m, data()).out, /Lun : 450 kcal/)
})

test("liquids use their density for nutrition", () => {
  const cat = { ...catalog, "sauce soja": { cat: "condiment", unite: "ml" as const, prix: 6, rayon: "Épicerie", placard: true, ciqual: "s", densite: 1.2 } }
  const table = { ...ciqual, s: food(60, 8, 5, 0, 0, 10) }
  const m = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "sauce soja", qte: 20, unite: "ml" }] })] })
  // sel : (260 × 0,2 + 20 ml × 1,2 × 10) / 100 / 2 = 1,46 ; sans densité 1,26
  assert.match(check(m, data({ catalog: cat, ciqual: table })).out, /sel 1,5 g/)
})

test("edible fraction scales nutrition, not shopping", () => {
  const cat = { ...catalog, "filet de dinde": { ...catalog["filet de dinde"], comestible: 0.5 } }
  const r = check(menu(), data({ catalog: cat }))
  // dinde : 260 g × 0,5 × 100 kcal / 100 / 2 = 65 au lieu de 130 → 450 − 65 = 385
  assert.match(r.out, /Dinde au riz : 385 kcal/)
  assert.match(r.out, /filet de dinde : besoin 260 g/)
})

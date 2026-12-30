import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { manquant, achatDe, dishCost, shopping } from "./courses.ts"
import { catalog, data, menu, plat, reference } from "./fixtures.ts"
import { dishNutrition } from "./nutrition.ts"
import type { Catalog, Plat } from "./types.ts"
import { enClair } from "./problemes.ts"

test("shopping rounds to packs, whole pieces and flags big leftovers", () => {
  const lines = (ingredients: Plat["ingredients"]) => menu({ plats: [plat({ ingredients })] })
  const beef = shopping(lines([{ nom: "bœuf haché 15 %", qte: 650, unite: "g" }]), catalog)[0]
  assert.deepEqual([beef.packs, beef.cost, beef.reste], [2, 13, 350])
  const eggs = shopping(lines([{ nom: "œuf", qte: 5, unite: "piece" }]), catalog)[0]
  assert.deepEqual([eggs.packs, eggs.cost], [1, 4.2])
  const onion = shopping(lines([{ nom: "oignon", qte: 320, unite: "g" }]), catalog)[0]
  assert.equal(onion.packs, 3)
  const safran = { ...catalog, safran: { cat: "epice", unite: "g" as const, prix: 20000, vendu_par: 3.3, rayon: "Épices" } }
  const split = shopping(lines([{ nom: "safran", qte: 1.1, unite: "g" }, { nom: "safran", qte: 2.2, unite: "g" }]), safran)[0]
  assert.equal(split.packs, 1)
  const r = check(lines([...plat().ingredients.slice(0, 2), { nom: "aubergine", qte: 400, unite: "g" }, { nom: "bœuf haché 15 %", qte: 10, unite: "g" }]), data())
  assert.deepEqual(
    r.warnings.map(enClair).filter((w) => w.startsWith("[reste]") && w.includes("bœuf")),
    ["[reste] bœuf haché 15 % : 490 g en trop (6,37 €), vendu par 500 g"],
  )
})

test("shopping at the market buys butcher meat at the weight asked, packaged goods still in packs", () => {
  const m = menu({ plats: [plat({ ingredients: [{ nom: "bœuf haché 15 %", qte: 650, unite: "g" }, { nom: "riz basmati", qte: 300, unite: "g" }] })] })
  const [beef, rice] = shopping(m, catalog, true)
  assert.deepEqual([beef.packs, beef.cost, beef.reste, achatDe(beef)], [0, 8.45, 0, "650 g"])
  assert.deepEqual([rice.packs, achatDe(rice)], [1, "1 × 1000 g"])
  const marche = check(m, data({ foyer: { ...data().foyer, lieu_courses: "marche" } }))
  assert.equal(marche.courses.find((c) => c.nom === "bœuf haché 15 %")?.achat, "650 g")
  const drive = check(m, data({ foyer: { ...data().foyer, lieu_courses: "drive" } }))
  assert.equal(drive.courses.find((c) => c.nom === "bœuf haché 15 %")?.achat, "2 × 500 g")
})

test("dish helpers expose consumed cost and nutrition per portion", () => {
  const m = menu()
  // dinde 260 g × 16 €/kg + riz 160 g × 3 €/kg + aubergine 400 g × 3,5 €/kg = 4,16 + 0,48 + 1,40
  assert.equal(dishCost(m, m.plats[0], catalog).toFixed(2), "6.04")
  assert.equal(Math.round(dishNutrition(m, m.plats[0], data()).values.kcal), 450)
  const onion = plat({ ingredients: [...plat().ingredients, { nom: "oignon", qte: 1, unite: "piece" }] })
  assert.deepEqual(dishNutrition(menu({ plats: [onion] }), onion, data()).missing, ["oignon"])
})

test("shopping: priced pantry, free water, spoons, cans and quarter pieces, leftovers with a storage tip", () => {
  const cat: Catalog = {
    ...catalog,
    eau: { cat: "epice", unite: "ml", prix: 0.004, rayon: "Épicerie", placard: true },
    "pois chiches en conserve": { cat: "legume", unite: "piece", prix: 2, poids_piece: 265, rayon: "Épicerie", conditionnement: "boîte de 400 g (265 g égouttés)" },
  }
  const ingredients = [
    ...plat().ingredients,
    { nom: "cumin", qte: 1.5, unite: "cs" },
    { nom: "eau", qte: 500, unite: "ml" },
    { nom: "pois chiches en conserve", qte: 600, unite: "g" },
    { nom: "œuf", qte: 3, unite: "piece" },
  ]
  const r = check(menu({ plats: [plat({ ingredients })] }), data({ catalog: cat, reference: { ...reference, gratuits: ["eau"] } }))
  assert.ok(![...r.courses, ...r.placard].some((x) => x.nom === "eau"))
  assert.deepEqual(r.placard, [
    { rayon: "Épices", nom: "cumin", quantite: "9 g (~1,5 cs)", achat: "9 g", cout: 0.36, verifier: [], recettes: [{ recette: "Dinde au riz", quantite: "9 g" }] },
  ])
  assert.deepEqual(r.courses.find((c) => c.nom === "pois chiches en conserve"), {
    rayon: "Épicerie",
    nom: "pois chiches en conserve",
    besoin: "2 ¼ boîtes (~600 g)",
    achat: "3 boîtes de 400 g (265 g égouttés)",
    surplus: true,
    cout: 6,
    verifier: [],
    recettes: [{ recette: "Dinde au riz", quantite: "2 ¼ boîtes (~600 g)" }],
  })
  assert.deepEqual(r.restes, [
    { nom: "riz basmati", quantite: "840 g", conseil: "au placard, bien fermé" },
    { nom: "pois chiches en conserve", quantite: "¾ boîte (~195 g)", conseil: "boîte entamée : à transvaser, 3 jours au frigo" },
    { nom: "œuf", quantite: "9 pièces (~495 g)", conseil: "œufs : au frigo, jusqu'à la date" },
  ])
})

test("what is still to buy, in the words of the shelf", () => {
  const cas: [string, string, ReturnType<typeof manquant>][] = [
    ["1 boîte de 400 g", "3 boîtes de 400 g", { texte: "2 boîtes de 400 g", part: 2 / 3 }],
    ["2 boîtes de 400 g", "3 boîtes de 400 g", { texte: "1 boîte de 400 g", part: 1 / 3 }],
    ["1 × 500 g", "2 × 500 g", { texte: "1 × 500 g", part: 0.5 }],
    ["1 ½ pièce (~225 g)", "4 pièces (~600 g)", { texte: "2 ½ pièces", part: 0.625 }],
    ["300 g (~2 pièces)", "500 g (~3 ¼ pièces)", { texte: "200 g", part: 0.4 }],
    ["500 g", "2 boîtes de 400 g", null],
    ["500 g", "300 g", null],
  ]
  for (const [achete, voulu, attendu] of cas) assert.deepEqual(manquant(achete, voulu), attendu)
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { rayonAjout } from "./ajouts.ts"
import type { Catalog } from "./types.ts"

const catalogue: Catalog = JSON.parse(readFileSync("data/ingredients.json", "utf8"))

test("un article saisi à la main prend le rayon de l'ingrédient du catalogue qu'il nomme", () => {
  assert.equal(rayonAjout("Pommes de terre à chair ferme 1,2 kg (raclette)", catalogue), "Fruits et légumes")
  assert.equal(rayonAjout("1 laitue (raclette)", catalogue), "Fruits et légumes")
  assert.equal(rayonAjout("Cornichons 1 bocal, si tu n'en as plus (raclette)", catalogue), catalogue.cornichon.rayon)
  assert.equal(rayonAjout("Champignons de Paris 400 g (raclette)", catalogue), "Fruits et légumes")
})

test("le nom le plus long l'emporte, et sans correspondance il n'y a pas de rayon", () => {
  const cat: Catalog = {
    pomme: { cat: "fruit", unite: "g", prix: 3, rayon: "Fruits et légumes" },
    "pomme de terre": { cat: "legume", unite: "g", prix: 2, rayon: "Épicerie" },
  }
  assert.equal(rayonAjout("3 pommes de terre", cat), "Épicerie")
  assert.equal(rayonAjout("pomme", cat), "Fruits et légumes")
  assert.equal(rayonAjout("pile AA (raclette)", catalogue), null)
  assert.equal(rayonAjout("terre de bruyère", cat), null)
})

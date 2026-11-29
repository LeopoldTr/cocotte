import { test } from "node:test"
import assert from "node:assert/strict"
import { etapesIncoherentes } from "./autonomie.ts"
import { reel } from "./fixtures.ts"

const burger = {
  ingredients: [
    { nom: "bœuf haché 5 %", qte: 600, unite: "g" },
    { nom: "oignon rouge", qte: 150, unite: "g" },
    { nom: "yaourt grec 0 %", qte: 200, unite: "g" },
    { nom: "aneth", qte: 8, unite: "g" },
  ],
}

test("a step of the old shared session, cooking for several dishes at once, is refused", () => {
  const ancien = {
    ...burger,
    etapes: [
      { texte: "Pickles : émincer 300 g d'oignon rouge (2 oignons rouges), bocal avec 8 cs de vinaigre." },
      { texte: "Sauce : 1 kg de yaourt grec 0 % + 40 g d'aneth. Répartir : 400 g joojeh, 200 g burger, 400 g mercimek." },
      { texte: "Burgers : façonner 4 boules de 150 g avec 600 g de bœuf haché 5 %." },
    ],
  }
  const erreurs = etapesIncoherentes(ancien, reel)
  assert.equal(erreurs.length, 3)
  assert.match(erreurs[0], /^etapes\.0 : 300 g de oignon rouge alors que la recette n'en apporte que 150 g/)
  assert.match(erreurs[1], /^etapes\.1 : 1 kg de yaourt grec 0 % alors que la recette n'en apporte que 200 g/)
  assert.match(erreurs[2], /^etapes\.1 : 40 g de aneth/)
})

test("a self-contained recipe passes: decimals, fractions, spoons, kilos and a remainder named again", () => {
  const recette = {
    ingredients: [...burger.ingredients, { nom: "parmesan", qte: 100, unite: "g" }, { nom: "sel", qte: 3, unite: "g" }, { nom: "riz basmati", qte: 1200, unite: "g" }],
    etapes: [
      { texte: "Pickles : émincer 150 g d'oignon rouge, 1/4 cc de sel et 0,25 cc de sel." },
      { texte: "Sauce : 200 g de yaourt grec 0 % + 8 g d'aneth ciselé." },
      { texte: "Râper 100 g de parmesan ; répartir les 50 g de parmesan restants sur le gratin." },
      { texte: "Cuire 1 200 g de riz basmati, soit 1,2 kg de riz basmati." },
      { texte: "Façonner 4 boules avec 600 g de bœuf haché 5 %." },
    ],
  }
  assert.deepEqual(etapesIncoherentes(recette, reel), [])
  assert.match(etapesIncoherentes({ ...recette, etapes: [...recette.etapes, { texte: "Cuire 1 500 g de riz basmati." }] }, reel)[0], /^etapes\.5 : 1 500 g de riz basmati alors que/)
})

test("every ingredient is used by a step or at serving, and a step doses nothing the recipe lacks", () => {
  const recette = {
    ingredients: [...burger.ingredients, { nom: "pomme de terre à chair ferme", qte: 600, unite: "g" }, { nom: "paprika fumé", qte: 2, unite: "cc" }],
    etapes: [
      { texte: "Pickles : émincer 150 g d'oignon rouge." },
      { texte: "Sauce : 200 g de yaourt grec 0 % + 8 g d'aneth + 30 g de crème fraîche épaisse." },
      { texte: "Façonner 4 boules de 150 g avec le bœuf." },
    ],
    jour_j: "Potatoes 300 g par repas, 20 min air fryer",
  }
  assert.deepEqual(etapesIncoherentes(recette, reel), [
    "etapes.1 : 30 g de crème fraîche épaisse, absent des ingrédients de la recette",
    "ingredients : pomme de terre à chair ferme n'apparaît dans aucune étape ni dans le jour J",
    "ingredients : paprika fumé n'apparaît dans aucune étape ni dans le jour J",
  ])
  const servies = { ...recette, etapes: recette.etapes.slice(0, 2).concat({ texte: "Façonner 4 boules de 150 g avec le bœuf." }), jour_j: "300 g de pommes de terre en quartiers avec 1 cc de paprika fumé, 20 min air fryer" }
  assert.deepEqual(etapesIncoherentes({ ...servies, etapes: servies.etapes.map((e) => ({ texte: e.texte.replace(" + 30 g de crème fraîche épaisse", "") })) }, reel), [])
})

test("a generic word names what the recipe prepares or a variety it has, not an intruder", () => {
  const recette = {
    ingredients: [{ nom: "oignon rouge", qte: 150, unite: "g" }, { nom: "riz basmati", qte: 300, unite: "g" }],
    etapes: [{ texte: "Ajouter les 100 g d'oignon émincé et 200 g de riz, mouiller avec 200 ml de bouillon de cuisson, verser 100 g de pâte." }],
  }
  assert.deepEqual(etapesIncoherentes(recette, reel), [])
})

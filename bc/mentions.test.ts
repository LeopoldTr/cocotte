import { test } from "node:test"
import assert from "node:assert/strict"
import { marquerIngredients, segments, structurer } from "./etapes.ts"
import { catalog, menu, plat, reference } from "./fixtures.ts"
import { annoterSession } from "./mentions.ts"
import type { Catalog } from "./types.ts"

// les morceaux marqués d'une étape écrite d'une traite : [texte, clé]
const marques = (texte: string, formes: { cle: string; nom: string }[], exclus: string[] = []) =>
  marquerIngredients(structurer(texte).gestes, formes, exclus)
    .flat()
    .flatMap((s) => ("ingredient" in s ? [[s.texte, s.ingredient]] : []))

test("an ingredient is marked at its first mention only, plural, capitalised or unaccented, across gestures", () => {
  assert.deepEqual(marques("Émincer les Oignons. Faire revenir l'oignon dans l'huile ; ajouter les carottes", [{ cle: "oignon", nom: "oignon" }, { cle: "carotte", nom: "carotte" }]), [
    ["Oignons", "oignon"],
    ["carottes", "carotte"],
  ])
  assert.deepEqual(marques("Ajouter la creme fraiche", [{ cle: "crème fraîche", nom: "crème fraîche" }]), [["creme fraiche", "crème fraîche"]])
})

test("the longest name wins, multi-word names stay whole and never match inside another word", () => {
  const formes = [
    { cle: "oignon", nom: "oignon" },
    { cle: "oignon rouge", nom: "oignon rouge" },
    { cle: "pomme de terre", nom: "pomme de terre" },
    { cle: "riz basmati", nom: "riz" },
  ]
  assert.deepEqual(marques("Couper l'oignon rouge et 2 pommes de terre, puis le riz ; garder la ciboulette et les oignonades", formes), [
    ["oignon rouge", "oignon rouge"],
    ["pommes de terre", "pomme de terre"],
    ["riz", "riz basmati"],
  ])
  assert.deepEqual(marques("Arroser de jus de pomme", [{ cle: "pomme de terre", nom: "pomme de terre" }]), [])
  assert.deepEqual(marques("Ajouter le rizotto", [{ cle: "riz", nom: "riz" }]), [])
})

test("a name with a percentage matches its base before the measure token, and the text around stays intact", () => {
  const gestes = marquerIngredients([segments("Mélanger le yaourt grec 0 % et l'ail")], [{ cle: "yaourt grec 0 %", nom: "yaourt grec 0 %" }])
  assert.deepEqual(gestes, [[{ texte: "Mélanger le " }, { texte: "yaourt grec", ingredient: "yaourt grec 0 %" }, { texte: " " }, { valeur: 0, unite: "%" }, { texte: " et l'ail" }]])
})

test("an accented single word must be written accented, and excluded phrases are skipped", () => {
  assert.deepEqual(marques("Cuire, mais garder le maïs croquant", [{ cle: "maïs doux", nom: "maïs" }]), [["maïs", "maïs doux"]])
  assert.deepEqual(marques("Porter à gros bouillons puis ajouter le bouillon", [{ cle: "bouillon de légumes", nom: "bouillon" }], ["gros bouillon"]), [["bouillon", "bouillon de légumes"]])
  assert.deepEqual(marques("Servir le poulet aux abricots, puis le poulet", [{ cle: "poulet", nom: "poulet" }], ["Poulet aux abricots"]), [["poulet", "poulet"]])
})

test("a session stored before the marking gains its ingredients at read time, without the free ones", () => {
  const cat: Catalog = { ...catalog, "riz blanc": { ...catalog["riz rond"], alias: ["riz"] }, sel: { cat: "epice", unite: "g", prix: 1, rayon: "Épices", placard: true } }
  const ancienne = { texte: "Saler et cuire le riz, puis le riz encore", min: 12, pour: ["a"], ...structurer("Saler et cuire le riz, puis le riz encore") }
  const m = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "sel", qte: 2, unite: "g" }] })], session: [ancienne, { texte: "Tout cuire", min: 5, pour: ["a"] }] })
  const annote = annoterSession(m, cat, { ...reference, libres: ["sel"] })
  assert.deepEqual(annote.session?.[0].gestes, [[{ texte: "Saler et cuire le " }, { texte: "riz", ingredient: "riz basmati" }, { texte: ", puis le riz encore" }]])
  // sans gestes (jamais structurée) : laissée telle quelle
  assert.equal(annote.session?.[1].gestes, undefined)
  assert.deepEqual(m.session?.[0].gestes, ancienne.gestes)
})

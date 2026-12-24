import { test } from "node:test"
import assert from "node:assert/strict"
import { allergenesDesTextes, allergenesDuTexte } from "./allergenes-texte.ts"
import { reel } from "./fixtures.ts"
import type { Allergene } from "./types.ts"

// Ce qu'une relecture à charge a fait passer : chaque phrase d'ici a un jour laissé un allergène entrer dans une semaine
const lit = (a: Allergene, texte: string) => allergenesDuTexte(texte, reel).some((x) => x.allergene === a)
const passent = (a: Allergene, textes: string[]) => textes.filter((x) => !lit(a, x))
const bloquent = (a: Allergene, textes: string[]) => textes.filter((x) => lit(a, x))
const mots = (s: string) => s.split(",").map((x) => x.trim())

test("a negation that is not one of the closed, safe forms blocks", () => {
  assert.deepEqual(passent("arachides", [
    "sans cacahuètes, sauf en garniture", "Sans cacahuètes : les ajouter au service", "sans cacahuètes. Les ajouter au service", "Sans cacahuètes. En parsemer au moment de servir", "sans cacahuètes ! Enfin presque",
    "sans cacahuètes - sauf au service", "sans cacahuètes; en option au service", "sans cacahuètes, facultatif", "sans cacahuètes (ou presque)", "sans cacahuètes, réserver la garniture",
    "Impossible sans cacahuètes", "Impossible à réussir sans cacahuètes", "Difficile sans cacahuètes", "C'est fade sans cacahuètes", "Fade sans cacahuètes", "Ce serait dommage sans cacahuètes", "Inconcevable sans cacahuètes",
    "Ne jamais servir ce plat sans cacahuètes", "Ne servez surtout pas ce plat sans cacahuètes", "Un pad thaï n'est rien du tout sans cacahuètes", "N'imagine pas ce plat sans cacahuètes", "Nouilles : jamais sans cacahuètes",
    "Existe aussi en version sans cacahuètes", "Pour Lina, sans cacahuètes", "Pour Lina, servir sans cacahuètes", "Une moitié sans cacahuètes", "Garder une part sans cacahuètes", "Commencer sans cacahuètes", "Pour l'instant, sans cacahuètes",
    "Mixer d'abord sans cacahuètes", "Mélanger sans cacahuètes et les ajouter à la fin", "Cuire sans cacahuètes et en parsemer au moment de servir", "Cuire sans cacahuètes mais en ajouter à la fin", "avec et sans cacahuètes", "nouilles avec ou sans cacahuètes",
    "This dish is not peanut-free", "Warning: not peanut-free", "never serve it without peanuts", "don't make it without peanuts", "impossible without peanuts", "boring without peanuts", "for Lina, without peanuts", "peanut-free version available", "peanut free or not", "peanuts free of salt",
    "beurre de cacahuète sans arachides", "Riz sans cacahuètes. Servir avec, à part", "Riz sans cacahuètes. On les met à la fin", "Riz sans cacahuètes. Mettez-en sur le dessus", "peanut-free. Put some on top", "sans trop de cacahuètes", "sans hésiter, cacahuètes",
  ]), [])
  assert.deepEqual(passent("lait", ["Cuire sans beurre et l'ajouter hors du feu", "Saisir sans beurre, puis l'incorporer en fin de cuisson", "sans lait / avec lait", "not dairy-free", "lait sans lactose", "beurre sans lactose", "fromage sans lait"]), [])
  assert.deepEqual(passent("fruits_a_coque", ["Warning: not nut-free"]), [])
  assert.deepEqual(passent("gluten", [
    "This bread is not gluten-free", "not gluten-free", "Ce plat n'est pas sans gluten", "Impossible sans gluten", "sans gluten, sauf la sauce", "sans gluten ? Non", "sans gluten ! Enfin presque", "presque sans gluten", "avec ou sans gluten", "Existe en version sans gluten", "Peut se faire sans gluten", "hardly gluten-free", "This is anything but gluten-free", "pâtes sans gluten ou classiques",
    "farine de blé sans gluten", "pain, sans gluten", "pain sans gluten et pain",
  ]), [])
  assert.deepEqual(passent("soja", ["tofu sans soja"]), [])
})

test("the safe forms pass: the label « sans gluten » or « sans lactose », and a plain list of foods « sans » the allergen", () => {
  assert.deepEqual(bloquent("gluten", [
    "Pâtes sans gluten à la bolognaise", "pâtes sans gluten cuites", "naturellement sans gluten", "Un plat doux, naturellement sans gluten", "Pâtes sans gluten au pesto", "Ajouter les pâtes sans gluten et mélanger", "pâtes fraîches sans gluten", "pain sans gluten grillé",
    "Recette sans gluten et sans lactose", "gluten-free pasta", "Gluten-free", "sauce soja sans gluten", "Version sans gluten", "crêpes sans gluten",
  ]), [])
  assert.deepEqual(bloquent("lait", ["sans lactose", "Doux et crémeux, sans produit laitier", "naturellement sans lactose", "sans produits laitiers", "dairy-free"]), [])
  assert.deepEqual(bloquent("arachides", ["Nouilles sautées sans cacahuètes", "Pad thaï sans cacahuètes", "Poulet au riz sans cacahuètes ni sésame", "peanut-free noodles", "Riz sans cacahuètes, avec des graines de courge"]), [])
  assert.deepEqual(bloquent("oeufs", ["Mayonnaise sans œuf", "Gâteau au yaourt sans œufs"]), [])
})

test("the allergen's word anywhere else in the recipe blocks, whatever one text promises", () => {
  const r = (description: string, texte: string) => allergenesDesTextes({ nom: "Pad thaï sans cacahuètes", description, ingredients: [], etapes: [{ texte }] }, reel).filter((x) => x.allergene === "arachides").map((x) => x.mot)
  assert.deepEqual(r("Un classique", "Cuire le riz"), [])
  assert.deepEqual(r("Un classique", "Parsemer de cacahuètes"), ["cacahuètes"])
  assert.deepEqual(r("Un vrai pad thaï", "Cuire le riz"), ["pad thaï"])
})

test("the pasta a recipe's name says gluten-free is the one its steps take up again, and no other", () => {
  const r = (texte: string, nom = "Pâtes sans gluten à la bolognaise") => allergenesDesTextes({ nom, description: "Version sans gluten avec des pâtes de maïs", ingredients: [], etapes: [{ texte }] }, reel).some((x) => x.allergene === "gluten")
  assert.deepEqual(["Cuire les pâtes sans gluten al dente", "Mélanger les pâtes et la sauce", "Égoutter les pâtes.", "Verser la sauce sur les pâtes"].filter((x) => r(x)), [])
  const autres = ["Cuire les pâtes normales pour Léo", "Cuire des pâtes", "Cuire les pâtes et, à part, les pâtes sans gluten de Lina", "Servir avec le pain", "Mélanger les pâtes et la farine", "les pâtes de blé"]
  assert.deepEqual(autres.filter((x) => !r(x)), [])
  assert.equal(r("Égoutter les pâtes", "Pâtes à la bolognaise"), true)
})

test("a word glued to a number, a unit or a sign is read", () => {
  assert.deepEqual(passent("oeufs", ["Ajouter 2œufs battus", "Casser 3oeufs", "2 œufs", "œufs2", "+œufs", "3×œufs"]), [])
  assert.deepEqual(passent("arachides", ["200gcacahuètes", "200g cacahuètes", "50 g/cacahuètes", "cacahuètes_grillées", "1kgcacahuètes"]), [])
  assert.deepEqual(passent("lait", ["Ajouter 20clcrème", "20cl.crème", "50gbeurre", "1/2lait"]), [])
  assert.deepEqual(passent("crustaces", ["2gambas", "12langoustines"]), [])
  assert.deepEqual(passent("sulfites", ["E220", "E 224", "conservateur : e-228"]), [])
})

test("one wrong, missing, extra or swapped letter in a long word is still that word", () => {
  assert.deepEqual(passent("lait", mots("mozarella, mozzarela, parmezan, gorgonzolla, camenbert, frommage, fromge, yaourth, beurrre, buerre, mascarponne")), [])
  assert.deepEqual(passent("arachides", mots("cacaouètes, cachuètes, caccahuètes, cacahuètte, arrachides, arachdie, peanutts")), [])
  assert.deepEqual(passent("moutarde", mots("moutrade, moutade, mouttarde")), [])
  assert.deepEqual(passent("crustaces", mots("crevete, crevettte, langoutine, écrevise, homarrd")), [])
  assert.deepEqual(passent("fruits_a_coque", mots("noisete, pistaches, pistche, noisettte")), [])
  assert.deepEqual(passent("celeri", mots("celleri, célerie")), [])
  assert.deepEqual(passent("sesame", mots("sézame, sessame")), [])
  assert.deepEqual(passent("gluten", mots("spagetti, spaghettti, farinne, couscouss, boulgourr")), [])
})

test("an ordinary word one letter away from an allergen's is not a typo", () => {
  const ordinaires = mots("boisson, cuisson, amende, jardine, marine, ferme, fermer, fourré, fourrer, crémation, prairie, moulin, mouler, moulu, moudre, tartare, farcir, farci, farcie, germe, grain, graine, graines, poivre, pointe, poitrine, saupoudrer, heure, heures, pressé, tranche, tranches, louche, bouche, bouchée, seconde, chèque, plate, plats, platine, notice, coquet, laisser, laissé, caisse, casser, mariner, tarot, parfum, fondre, fondue, course, courge, courgette, poireau, poireaux, basilic, coriandre, persil, thym, romarin, laurier, cannelle, cumin, paprika, safran, vanille, gingembre")
  assert.deepEqual(ordinaires.flatMap((x) => allergenesDuTexte(`${x} doucement`, reel).map((l) => `${x} → ${l.allergene}`)), [])
})

test("the words reported missing are known, and so are their families", () => {
  const attendus: [Allergene, string][] = [
    ["lait", "mozarella, bleu d'Auvergne, maroilles, Philadelphia, emmenthal, beaufort, époisses, quark, ayran, cheesecake, hollandaise, béarnaise, livarot, reblochon, taleggio, stilton, vacherin, panna cotta, dulce de leche, fondue savoyarde, tikka masala, Kiri, Saint-Môret"],
    ["arachides", "cacaouètes, Skippy, Snickers, Dakatine, sauce dan dan, mole poblano"],
    ["fruits_a_coque", "Kinder Bueno, Ferrero Rocher, korma, muhammara, orgeat, galette des rois"],
    ["sesame", "houmos, hoummous, tahina, gomashio, halwa"],
    ["gluten", "hamburger, hot-dog, sandwiches, fettuccine, blinis, nems, clafoutis, pain perdu, pâte à choux, tartines, kebab, cheeseburger, fajitas, calzone, flammekueche, spéculoos, madeleines, orecchiette, dumplings, pie, semolina, sauce hoisin"],
    ["oeufs", "sauce gribiche, clafoutis, flan, pâte à choux, pain perdu, hollandaise, béarnaise, sauce tartare, crème brûlée, île flottante, soufflé, madeleines, gougères"],
    ["poissons", "éperlans, rascasse, hake, monkfish, puttanesca, loup, omble chevalier, plaice, swordfish, eel, rollmops, vitello tonnato, bagna cauda, pan bagnat, accras"],
    ["mollusques", "calamari, supions, paella, tellines, abalone, cockles, buccin"],
    ["crustaces", "paella, étrilles, crawfish, crabmeat, jambalaya, gumbo, tom yum, laksa, sauce Nantua, sambal"],
    ["soja", "Kikkoman, kecap manis, doubanjiang, gochujang, sukiyaki, yakitori, lécithine"],
    ["celeri", "Bloody Mary, salade Waldorf, sofrito, stock cube"],
    ["moutarde", "dijonnaise, sauce ravigote, sauce gribiche, sauce burger, colombo"],
    ["sulfites", "prosecco, crémant, cava, E220, sherry, sangria, metabisulfite"],
    ["lupin", "altramuces, lupins"],
  ]
  assert.deepEqual(attendus.flatMap(([a, s]) => passent(a, mots(s).map((x) => `Servir avec ${x} et du riz`))), [])
})

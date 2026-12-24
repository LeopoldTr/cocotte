import { test } from "node:test"
import assert from "node:assert/strict"
import { allergenesDesTextes, allergenesDuTexte } from "./allergenes-texte.ts"
import { reel } from "./fixtures.ts"
import { FAMILLES } from "./allergenes-familles.ts"
import { MOTS } from "./allergenes-mots.ts"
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

test("« sans gluten » is not believed when the text gives the food back to someone, or leaves the choice", () => {
  assert.deepEqual(passent("gluten", [
    "Servir avec des pâtes sans gluten pour Lina, classiques pour les autres", "Pain sans gluten de préférence", "Pâtes sans gluten. Des classiques pour les autres", "Better with regular, gluten-free pasta falls apart",
    "Pâtes sans gluten au choix", "Pâtes sans gluten selon les convives", "Pâtes sans gluten, à défaut des classiques", "Pâtes sans gluten, sinon du normal", "Éviter les pâtes sans gluten",
    "Pâtes sans gluten, normales pour nous", "Pâtes sans gluten pour les allergiques", "Pâtes sans gluten sauf pour Léo", "Pain sans gluten ou ordinaire", "Pain sans gluten si possible", "Biscuits sans gluten ajouté", "gluten-free pasta for Lina, plain for us",
    "kamut sans gluten", "farro sans gluten", "freekeh sans gluten", "boulgour sans gluten",
  ]), [])
  const r = (nom: string, texte: string) => allergenesDesTextes({ nom, description: "", ingredients: [], etapes: [{ texte }] }, reel).some((x) => x.allergene === "gluten")
  assert.equal(r("Pâtes sans gluten pour Lina, classiques pour nous", "Cuire les pâtes dans deux casseroles"), true)
})

test("in every field, a text with an unknown word excuses nothing: neither its own « sans gluten », nor the pasta the recipe's name says gluten-free", () => {
  const nom = "Pâtes sans gluten à la bolognaise"
  const champs: Record<string, (texte: string) => object> = {
    nom: (texte) => ({ nom: `${nom}. ${texte}` }),
    description: (description) => ({ description }),
    cuisine: (cuisine) => ({ cuisine }),
    ingrédient: (x) => ({ ingredients: [{ nom: x, qte: 1, unite: "g" }] }),
    "titre d'étape": (titre) => ({ etapes: [{ titre, texte: "Cuire" }] }),
    étape: (texte) => ({ etapes: [{ texte }] }),
    "jour J": (jour_j) => ({ jour_j }),
    rangement: (rangement) => ({ rangement }),
  }
  const gluten = (champ: string, texte: string) => allergenesDesTextes({ nom, ingredients: [], ...champs[champ](texte) }, reel).some((x) => x.allergene === "gluten")
  const partout = (textes: string[]) => Object.keys(champs).flatMap((champ) => textes.map((texte) => ({ champ, texte, lu: gluten(champ, texte) })))
  const inconnus = [
    "Cuire les pâtes, puis les classiques pour les autres", "Cuire les pâtes dans une casserole, les classiques dans une autre", "Servir les pâtes à Lina, des classiques aux autres", "Cuire les pâtes. Des normales pour Léo", "Mélanger les pâtes et la sauce, sauf pour Léo",
    "Cuire les pâtes sans gluten, puis les classiques pour les autres", "Pâtes sans gluten pour Lina",
  ]
  assert.deepEqual(partout(inconnus).filter((x) => !x.lu), [])
  assert.deepEqual(partout(["Mélanger les pâtes et la sauce", "Cuire les pâtes sans gluten", "Garder les pâtes et la sauce dans des boîtes hermétiques", "Pendant ce temps, cuire les pâtes"]).filter((x) => x.lu), [])
})

test("a fish stays a fish whatever its cut and its adjective, « lieu frais » included", () => {
  const noms = [...MOTS.poissons, ...FAMILLES.filter((f) => f.allergenes.includes("poissons")).flatMap((f) => f.mots)]
  const morceaux = mots("dos de X, filet de X, pavé de X, darne de X, tranche de X, steak de X, queue de X, joues de X, 200 g de X, X frais, X surgelé, X entier, X cru, X fumé, X grillé, X blanc, X noir, X sans peau, X de ligne, X au four, dos de X frais, filet de X surgelé, pavé de X fumé")
  assert.deepEqual(passent("poissons", noms.flatMap((nom) => morceaux.map((m) => `Ajouter ${m.replace("X", nom)}`))), [])
  assert.deepEqual(passent("poissons", ["Poêler un dos de lieu frais", "Ajouter 200 g de lieu frais", "un pavé de lieu frais", "un filet de lieu frais", "lieu jaune", "lieu noir"]), [])
  assert.deepEqual(bloquent("poissons", ["Garder dans un lieu frais et sec", "Conserver en lieu sûr", "De l'huile au lieu de la crème"]), [])
})

test("« bleu » is a cheese, except for a doneness, a fish cooked « au bleu » and a colour", () => {
  assert.deepEqual(passent("lait", ["Parsemer de bleu émietté", "Endives au bleu", "sauce au bleu", "bleu fondu", "Ajouter le bleu", "du bleu", "Burger bœuf-bleu", "Pizza bœuf bleu oignons", "Salade chou bleu noix", "Servir le steak bleu, puis parsemer de bleu"]), [])
  assert.deepEqual(bloquent("lait", ["steak bleu", "steaks bleus", "Servir la viande bleue", "truite au bleu", "thon bleu", "colorant bleu", "un torchon bleu", "maïs bleu"]), [])
})

test("accents, hyphens, spaces, doubled and swapped letters do not hide a word, nor an expression", () => {
  assert.deepEqual(passent("mollusques", mots("Saint-Jaques, saint jaques, SaintJacques, Saint–Jacques")), [])
  assert.deepEqual(passent("poissons", mots("nuoc-man, nuoc man, nuocman, nuoc mâm, soumon, samuon")), [])
  assert.deepEqual(passent("oeufs", mots("ouefs, ouef, oeuffs")), [])
  assert.deepEqual(passent("gluten", mots("hotdog, hot dogs, croque, croquemonsieur, croque monsieur, croque-monsieurs")), [])
  assert.deepEqual(passent("arachides", mots("padthai, pad-thai, pad taï, cacahouettte")), [])
  assert.deepEqual(passent("lait", mots("cremme, créme, crèmme, fromagge, beure")), [])
  assert.deepEqual(passent("soja", mots("tofuu, toffu")), [])
  assert.deepEqual(passent("mollusques", ["Huiler les moules, les ouvrir à feu vif"]), [])
})

test("an unverified learned item does not make its own misspelling a known word", () => {
  const appris = { ...reel, "beurre de cacaouètes": { ...Object.values(reel)[0], alias: [], allergenes: [], appris: true as const } }
  assert.ok(allergenesDuTexte("Ajouter les cacaouètes", appris).some((x) => x.allergene === "arachides"))
})

test("everyday cooking does not ask for a confirmation", () => {
  const phrases = ["Faire blondir l'oignon", "Saler et poivrer", "Rincer le riz en grains", "Taboulé de chou-fleur en semoule", "Essuyer avec la patte"]
  assert.deepEqual(phrases.flatMap((x) => allergenesDuTexte(x, reel).map((l) => `${x} → ${l.allergene}`)), [])
})

const NOM = "Pâtes sans gluten à la bolognaise"
const lue = (champs: object) => ({ nom: NOM, ingredients: [], ...champs })
const etapes = (...textes: string[]) => ({ etapes: textes.map((texte) => ({ texte })) })
const ingredient = (nom: string) => ({ ingredients: [{ nom, qte: 1, unite: "g" as const }] })
const gluten = (champs: object) => allergenesDesTextes(lue(champs), reel).some((x) => x.allergene === "gluten")

test("a second version for other people, told in another text, takes back every « sans » of the recipe, in both orders", () => {
  const sans = "Cuire les pâtes"
  const indices = [
    "Cuire les classiques pour les autres", "Cuire les normales à part", "Cuire aussi des ordinaires", "Des blanches pour les autres", "Servir le reste de la famille", "Version avec des blanches", "Des blanches pour Léo", "Celles de Léo cuisent à part",
    "Pour ceux qui préfèrent, des blanches", "Des blanches pour nous", "Cook the regular ones", "Serve the others", "Des normalles à part",
  ]
  const placees = indices.flatMap((x): [string, object][] => [
    [`étape puis étape : ${x}`, etapes(sans, x)],
    [`étape puis étape, inversées : ${x}`, etapes(x, sans)],
    [`étape puis jour J : ${x}`, { ...etapes(sans), jour_j: x }],
    [`jour J puis étape : ${x}`, { ...etapes(x), jour_j: sans }],
    [`étape puis rangement : ${x}`, { ...etapes(sans), rangement: x }],
    [`rangement puis étape : ${x}`, { ...etapes(x), rangement: sans }],
    [`ingrédient et étape : ${x}`, { ...ingredient(x), ...etapes(sans) }],
    [`description et étape : ${x}`, { description: x, ...etapes(sans) }],
  ])
  assert.deepEqual(placees.filter(([, champs]) => !gluten(champs)).map(([cas]) => cas), [])
  assert.equal(gluten({ ...ingredient("spirales sans gluten"), ...etapes("Cuire les classiques pour les autres") }), true)
  assert.equal(gluten({ ...ingredient("spirales classiques"), ...etapes("Cuire les spirales sans gluten") }), true)
  const arachides = (nom: string, ...textes: string[]) => allergenesDesTextes({ nom, ingredients: [], ...etapes(...textes) }, reel).some((x) => x.allergene === "arachides")
  assert.equal(arachides("Nouilles sautées sans cacahuètes", "Cuire le riz", "En parsemer pour les autres"), true)
  assert.equal(arachides("Nouilles sautées sans cacahuètes", "Cuire le riz"), false)
})

test("an everyday turn of phrase is not a second version", () => {
  const phrases = ["Ajouter les autres ingrédients", "Mélanger aux autres légumes", "Un grand classique de la cuisine italienne", "Un classique", "Un plat classique", "Dorer d'un côté puis de l'autre", "Cuire le riz dans une casserole, les légumes dans une autre", "Garder le reste de la sauce", "Garder la sauce à part", "Cuire le riz à part", "Cuire les carottes séparément", "Une recette traditionnelle", "Servir à température normale", "Pour la sauce, mixer", "Pour La Sauce", "Pour 4 personnes", "Pour quatre personnes", "Pour 4 à 6 portions", "Garder au frigo pour 3 jours", "Pour la semaine", "Pour servir, parsemer de persil", "Pour le riz, compter 12 min", "Mélanger pour lier la sauce", "Pour la cuisson du riz", "for 10 minutes", "for the sauce", "Ajouter le persil en pluie", "Remuer en ajoutant l'eau", "Congeler les autres portions"]
  assert.deepEqual(phrases.filter((x) => gluten(etapes("Cuire les pâtes", x))), [])
})

test("« pour » anyone, « en ajouter » and « à part » take back every « sans » of the recipe, whoever it is and wherever they stand", () => {
  const phrases = [
    "Pour Léo, en ajouter au moment de servir", "En ajouter pour Léo au moment de servir", "Pour les enfants, en ajouter au moment de servir", "Pour les autres, en ajouter au moment de servir", "Pour Léo, cuire les blanches", "POUR LÉO, cuire les blanches", "pour léo, cuire les blanches", "For Leo, cook the white ones",
    "Léo en ajoute dans son bol", "En ajouter sur la part de Léo", "Sauf Lina, tout le monde en ajoute", "Pour mon mari, en ajouter", "Garder les vraies pour les enfants", "Des blanches pour papa", "Des blanches pour les invités", "Parfait pour les enfants",
    "Pour Marie, des blanches", "Pour Madeleine, des blanches", "Pour les petits, des blanches", "Pour servir aux petits", "Pour la sauce de Léo", "Pour 2 enfants, des blanches", "Pour les personnes qui en veulent",
    "En ajouter au moment de servir", "Chacun en ajoute à son goût", "Ajoutez-en à table", "Ajouter-en", "Des blanches à part", "En garder à part", "Garder à part 3 jours", "La sauce de Léo à part", "Léo à part", "Cuire les blanches séparément",
  ]
  const passe = (nom: string, a: Allergene, champs: object) => !allergenesDesTextes({ nom, ingredients: [], ...champs }, reel).some((x) => x.allergene === a)
  assert.deepEqual(phrases.filter((x) => passe("Nouilles sautées sans cacahuètes", "arachides", { jour_j: x }) || passe("Nouilles sautées sans cacahuètes", "arachides", etapes("Cuire le riz", x)) || passe(NOM, "gluten", etapes("Cuire les pâtes", x))), [])
})

test("St, Ste, Saint and Sainte are the same word, with or without a hyphen", () => {
  assert.deepEqual(passent("lait", ["Parsemer de St Nectaire", "Poulet au St-Nectaire", "St. Nectaire", "Ajouter le St Marcellin et gratiner", "Servir avec une Ste Maure", "Ste-Maure", "St Félicien", "St Môret", "Ajouter du Saint Agur", "St-Agur", "Servir avec du Port Salut", "Port-Salut", "Chaumes"]), [])
  assert.deepEqual(passent("mollusques", ["noix de St Jacques", "St-Jacques"]), [])
  assert.deepEqual(bloquent("lait", ["Un plat de la Saint-Valentin", "eau chaude", "assiettes chaudes"]), [])
})

test("every French cheese with a protected name is milk, and the cattle of the same name is not", () => {
  const fromages = mots("Abondance, Banon, Beaufort, Bleu d'Auvergne, Bleu de Gex, Bleu des Causses, Bleu du Vercors-Sassenage, Brie de Meaux, Brie de Melun, Brocciu, Camembert de Normandie, Cantal, Chabichou du Poitou, Chaource, Charolais, Chevrotin, Comté, Crottin de Chavignol, Époisses, Fourme d'Ambert, Fourme de Montbrison, Laguiole, Langres, Livarot, Mâconnais, Maroilles, Mont d'Or, Vacherin du Haut-Doubs, Morbier, Munster, Géromé, Neufchâtel, Ossau-Iraty, Pélardon, Picodon, Pont-l'Évêque, Pouligny-Saint-Pierre, Reblochon, Rigotte de Condrieu, Rocamadour, Roquefort, Saint-Nectaire, Sainte-Maure de Touraine, Salers, Selles-sur-Cher, Tome des Bauges, Tomme céronnée, Valençay, Brillat-Savarin, Cancoillotte, Emmental de Savoie, Gruyère, Raclette de Savoie, Saint-Marcellin, Soumaintrain, Tomme de Savoie, Tomme des Pyrénées")
  assert.deepEqual(passent("lait", fromages.flatMap((x) => [x, `Servir avec ${x} et du riz`, `Parsemer de ${x} râpé`])), [])
  assert.deepEqual(bloquent("lait", ["Saler et poivrer", "Saler le bœuf", "entrecôte charolaise", "bœuf charolais", "viande de Salers", "vin du Mâconnais"]), [])
  assert.deepEqual(passent("sulfites", ["vin du Mâconnais"]), [])
})

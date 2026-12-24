import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { avec, data, errs, foyer, menu, personne, plat, reel, reference, warns } from "./fixtures.ts"
import { alertes, correspond, correspondances, etiquettes } from "./regimes.ts"
import type { Catalog, Personne } from "./types.ts"
import { enClair } from "./problemes.ts"

test("a free term catches whole words of a name or an alias, plurals tolerated, never the category; known labels read the annotations", () => {
  const cas: [string, string, boolean][] = [
    ["champignons", "champignon de Paris", true],
    ["champignons", "shiitaké", true],
    ["Cuisses de poulet", "cuisse de poulet", true],
    ["lait", "lait demi-écrémé", true],
    ["lait", "laitue", false],
    ["légume", "aubergine", false],
    ["?", "sel", false],
    // un terme de goût attrape les noms où il est un mot entier : le vinaigre de vin en est, pas le balsamique
    ["vin", "vin rouge", true],
    ["vin", "vinaigre de vin rouge", true],
    ["vin", "vinaigre balsamique", false],
    ["épicé", "piment d'Espelette", true],
    ["épicés", "harissa", true],
    ["pimenté", "piment frais", true],
    ["fort", "chorizo", true],
    ["épicé", "sel", false],
    ["épicé", "cumin", false],
    ["porc", "lardon fumé", true],
    ["porc", "jambon blanc", true],
    ["porc", "chorizo", true],
    ["porc", "filet de dinde", false],
    ["viande", "bouillon de volaille", true],
    ["viande", "fond de veau", true],
    ["viande", "pavé de saumon", false],
    ["viandes rouges", "bœuf haché 5 %", true],
    ["viande rouge", "chipolata", true],
    ["viande rouge", "blanc de poulet", false],
    ["viande rouge", "magret de canard", false],
    ["viande rouge", "foie de volaille", false],
    ["poisson", "crevette crue", true],
    ["fruits de mer", "moule", true],
    ["fruits de mer", "pavé de saumon", false],
    ["produits laitiers", "beurre doux", true],
    ["laitages", "lait de coco", false],
    ["lactose", "parmesan", true],
    ["œufs", "mayonnaise", true],
    ["gluten", "sauce soja", true],
    ["gluten", "riz basmati", false],
    // les trous du test utilisateur : catégories d'allergènes et régimes écrits en « ne mange pas »
    ["arachide", "beurre de cacahuète", true],
    ["fruits à coque", "pesto", true],
    ["fruits à coque", "noix de coco râpée", false],
    ["végétarien", "filet de dinde", true],
    ["végétarien", "pavé de saumon", true],
    ["végétarien", "œuf", false],
    ["vegan", "miel", true],
    ["pescétarien", "pavé de saumon", false],
  ]
  assert.deepEqual(cas.filter(([terme, nom, oui]) => correspond(terme, nom, reel[nom]) !== oui), [])
  assert.deepEqual(correspondances("champignons", reel), ["champignon de Paris", "shiitaké"])
  // pas de libellé « alcool » : rien du catalogue ne s'appelle ainsi
  assert.deepEqual(correspondances("alcool", reel), [])
})

const satay = (...noms: string[]) => menu({ plats: [plat({ nom: "Poulet satay", ingredients: noms.map((nom) => ({ nom, qte: 100, unite: "g" })) })] })

test("an allergen of anyone in the household blocks the dish: the whole session is cooked together", () => {
  const d = avec(personne("Léo"), personne("Lina", { allergenes: ["arachides", "lait"] }))
  assert.deepEqual(errs(satay("blanc de poulet", "beurre de cacahuète", "riz basmati"), "[allergene]", d), ["[allergene] arachides : beurre de cacahuète (Poulet satay) — Lina"])
  assert.deepEqual(errs(satay("pesto"), "[allergene]", avec(personne("Inès", { allergenes: ["fruits_a_coque"] }))), ["[allergene] fruits à coque : pesto (Poulet satay) — Inès"])
})

test("diets and no-pork read the animal origins; « ne mange pas » blocks, « préfère éviter » warns", () => {
  const d = avec(personne("Inès", { regime: "vegetarien" }), personne("Sam", { sans_porc: true, exclus: ["champignons"], a_eviter: ["poivron"] }))
  const m = satay("blanc de poulet", "lardon fumé", "champignon de Paris", "poivron rouge")
  assert.deepEqual(errs(m, "[exclu]", d), [
    "[exclu] Poulet satay : blanc de poulet — Inès (régime végétarien)",
    "[exclu] Poulet satay : lardon fumé — Inès (régime végétarien)",
    "[exclu] Poulet satay : lardon fumé — Sam (sans porc)",
    "[exclu] Poulet satay : champignon de Paris — Sam ne mange pas champignons",
  ])
  assert.deepEqual(warns(m, "[à éviter]", d), ["[à éviter] Poulet satay : poivron rouge — Sam préfère éviter poivron"])
  const regimes: [Personne["regime"], string, boolean][] = [
    ["omnivore", "lardon fumé", false],
    ["pescetarien", "blanc de poulet", true],
    ["pescetarien", "pavé de saumon", false],
    ["vegetarien", "pavé de saumon", true],
    ["vegetarien", "œuf", false],
    ["vegetalien", "miel", true],
    ["vegetalien", "beurre doux", true],
    ["vegetalien", "tofu ferme", false],
  ]
  assert.deepEqual(regimes.filter(([regime, nom, bloque]) => (errs(satay(nom), "[exclu]", avec(personne("X", { regime }))).length > 0) !== bloque), [])
  // une fiche apprise peut dire porc sans dire viande : le porc reste de la viande
  const appris: Catalog = { ...reel, "saucisse de couenne": { cat: "viande", unite: "g", prix: 10, rayon: "Boucherie", allergenes: [], animal: ["porc"], appris: true } }
  const pesco = data({ catalog: appris, foyer: { ...foyer, exclus: [], a_eviter: [], personnes: [personne("Inès", { regime: "pescetarien" })] } })
  assert.deepEqual(errs(satay("saucisse de couenne"), "[exclu]", pesco), ["[exclu] Poulet satay : saucisse de couenne — Inès (régime pescétarien)"])
})

test("packaged shopping lines and pantry items carry the household's allergies to check on the label", () => {
  const m = menu({ plats: [plat({ ingredients: [{ nom: "riz basmati", qte: 160, unite: "g" }, { nom: "aubergine", qte: 400, unite: "g" }, { nom: "huile d'olive", qte: 2, unite: "cs" }, { nom: "sel", qte: 2, unite: "g" }] })] })
  const libres = { ...reference, libres: ["sel", "poivre", "eau"] }
  const r = check(m, { ...avec(personne("Lina", { allergenes: ["fruits_a_coque", "arachides"] }), personne("Sam", { allergenes: ["arachides"] })), reference: libres })
  // sel, poivre et eau n'ont rien à cacher : pas de ligne « vérifier » qui noierait les autres
  assert.deepEqual(Object.fromEntries([...r.courses, ...r.placard].map((c) => [c.nom, c.verifier])), {
    "riz basmati": ["arachides", "fruits_a_coque"],
    aubergine: [],
    "huile d'olive": ["arachides", "fruits_a_coque"],
    sel: [],
  })
  const sans = check(m, { ...avec(personne("Léo")), reference: libres })
  assert.deepEqual([...sans.courses, ...sans.placard].map((c) => c.verifier), [[], [], [], []])
})

test("a learned ingredient without allergens or origin is unknown, not free of them: warn and check its label", () => {
  const appris: Catalog = { ...reel, "piment oiseau": { cat: "legume", unite: "g", prix: 30, rayon: "Fruits et légumes", appris: true } }
  const m = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "piment oiseau", qte: 10, unite: "g" }] })] })
  const run = (cat: Catalog, ...personnes: Personne[]) => check(m, data({ catalog: cat, foyer: { ...foyer, exclus: [], a_eviter: [], personnes } }))
  const r = run(appris, personne("Lina", { allergenes: ["arachides"] }), personne("Inès", { regime: "vegetarien" }), personne("Sam", { sans_porc: true }))
  assert.deepEqual(r.warnings.map(enClair).filter((w) => w.startsWith("[étiquette]")), [
    "[étiquette] allergènes inconnus : piment oiseau (Dinde au riz) — vérifier l'étiquette",
    "[étiquette] origine inconnue : piment oiseau (Dinde au riz) — vérifier l'étiquette",
  ])
  assert.deepEqual(r.courses.find((c) => c.nom === "piment oiseau")?.verifier, ["arachides", "viande", "poisson", "porc"])
  // rien à vérifier pour un foyer sans allergie ni régime ; une fiche apprise annotée, même vide, est connue
  assert.deepEqual(run(appris, personne("Léo")).warnings.map(enClair).filter((w) => w.startsWith("[étiquette]")), [])
  const annote = { ...appris, "piment oiseau": { ...appris["piment oiseau"], allergenes: [], animal: [] } }
  const connu = run(annote, personne("Lina", { allergenes: ["arachides"] }), personne("Inès", { regime: "vegetarien" }))
  assert.deepEqual([connu.warnings.map(enClair).filter((w) => w.startsWith("[étiquette]")), connu.courses.find((c) => c.nom === "piment oiseau")?.verifier], [[], []])
})

test("recipe labels tell the diets it fits, its allergens and its heat; an unknown origin promises nothing", () => {
  const lignes = (...noms: string[]) => noms.map((nom) => ({ nom, qte: 100, unite: "g" }))
  assert.deepEqual(etiquettes({ ingredients: lignes("blanc de poulet", "pâtes", "parmesan", "harissa") }, reel), { vegetarien: false, vegetalien: false, sans_porc: true, allergenes: ["gluten", "lait"], piquant: true, inconnus: [] })
  assert.deepEqual(etiquettes({ ingredients: lignes("œuf", "riz basmati") }, reel), { vegetarien: true, vegetalien: false, sans_porc: true, allergenes: ["oeufs"], piquant: false, inconnus: [] })
  assert.deepEqual(etiquettes({ ingredients: lignes("tofu ferme", "sauce soja") }, reel), { vegetarien: true, vegetalien: true, sans_porc: true, allergenes: ["gluten", "soja"], piquant: false, inconnus: [] })
  assert.deepEqual([etiquettes({ ingredients: lignes("pavé de saumon") }, reel).vegetarien, etiquettes({ ingredients: lignes("lardon fumé") }, reel).sans_porc], [false, false])
  const appris: Catalog = { ...reel, "piment oiseau": { cat: "legume", unite: "g", prix: 30, rayon: "Fruits et légumes", appris: true } }
  // ses allergènes sont inconnus : la fiche ne peut pas dire « aucun allergène »
  assert.deepEqual(etiquettes({ ingredients: lignes("piment oiseau") }, appris), { vegetarien: false, vegetalien: false, sans_porc: false, allergenes: [], piquant: false, inconnus: ["piment oiseau"] })
})

test("an idea's alerts say who cannot eat what, in plain words, the most serious first", () => {
  const lignes = ["blanc de poulet", "beurre de cacahuète", "champignon de Paris", "shiitaké", "poivron rouge", "lardon fumé"].map((nom) => ({ nom, qte: 100, unite: "g" }))
  const personnes = [personne("Inès", { regime: "vegetarien", allergenes: ["arachides"] }), personne("Sam", { sans_porc: true, exclus: ["champignons"], a_eviter: ["poivron"] })]
  assert.deepEqual(alertes({ ingredients: lignes }, personnes, reel), [
    "allergie d'Inès : arachides (beurre de cacahuète)",
    "Inès ne la mangera pas (régime végétarien) : un autre plat lui sera servi",
    "Sam ne la mangera pas (ne mange pas champignons, sans porc) : un autre plat lui sera servi",
    "Sam préfère éviter poivron : poivron rouge",
  ])
  const appris: Catalog = { ...reel, "piment oiseau": { cat: "legume", unite: "g", prix: 30, rayon: "Fruits et légumes", appris: true } }
  assert.deepEqual(alertes({ ingredients: [{ nom: "piment oiseau", qte: 5, unite: "g" }] }, [personne("Lina", { allergenes: ["lait"] })], appris), ["allergènes inconnus : piment oiseau — vérifier l'étiquette"])
})

test("« épicé » and « lait » no longer block salt, spices or lettuce", () => {
  const d = avec(personne("Sam", { exclus: ["épicé", "lait"] }))
  assert.deepEqual(errs(satay("sel", "cumin", "laitue", "riz basmati"), "[exclu]", d), [])
  assert.deepEqual(errs(satay("piment d'Espelette", "lait demi-écrémé"), "[exclu]", d), [
    "[exclu] Poulet satay : piment d'Espelette — Sam ne mange pas épicé",
    "[exclu] Poulet satay : lait demi-écrémé — Sam ne mange pas lait",
  ])
})

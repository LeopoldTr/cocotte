import { test } from "node:test"
import assert from "node:assert/strict"
import { MOTS } from "./allergenes-mots.ts"
import { FAMILLES } from "./allergenes-familles.ts"
import { cleDe, lexiqueDe } from "./allergenes-lexique.ts"
import { allergenesDesTextes, allergenesDuTexte } from "./allergenes-texte.ts"
import { check } from "./check.ts"
import { avec, errs, menu, personne, plat, reel } from "./fixtures.ts"
import { alertes, etiquettes } from "./regimes.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene, Catalog } from "./types.ts"

const lus = (texte: string, cat: Catalog = reel) => [...new Set(allergenesDuTexte(texte, cat).map((x) => x.allergene))].sort()
// les textes dont la lecture diffère de l'attendu, avec ce qui a été lu
const ecarts = (cas: [string, Allergene[]][]) => cas.flatMap(([texte, attendu]) => (lus(texte).join() === [...attendu].sort().join() ? [] : [`${texte} → ${lus(texte).join(", ") || "rien"}`]))
// ceux où cet allergène est lu, ou ne l'est pas
const vus = (a: Allergene, textes: string[]) => textes.filter((x) => lus(x).includes(a))
const manques = (a: Allergene, textes: string[]) => textes.filter((x) => !lus(x).includes(a))

test("every name and alias of an allergenic catalogue item is found in a sentence, whatever its case, accents and plural", () => {
  const formes = (nom: string) => [nom, nom.toUpperCase(), nom.normalize("NFD"), nom.normalize("NFD").replace(/\p{M}/gu, ""), /[sx]$/.test(nom) ? nom : `${nom}s`]
  const rates = Object.entries(reel).flatMap(([cle, it]) =>
    [cle, ...(it.alias ?? [])]
      // un plat de légumes à la poêle n'est pas l'article surgelé du même nom
      .filter((nom) => !["poêlée de légumes", "poêlée asiatique"].includes(nom))
      .flatMap((nom) => formes(nom).flatMap((f) => (it.allergenes ?? []).filter((a) => !lus(`Ajouter les ${f}, puis mélanger`).includes(a)).map((a) => `${f} : ${a}`))),
  )
  assert.deepEqual(rates, [])
})

test("the everyday words of the 14 allergens are found, in French and English", () => {
  assert.deepEqual(ALLERGENES.flatMap((a) => MOTS[a].filter((mot) => !lus(`Servir avec ${mot}.`).includes(a)).map((mot) => `${mot} : ${a}`)), [])
  assert.deepEqual(FAMILLES.flatMap(({ allergenes, mots }) => mots.flatMap((mot) => allergenes.filter((a) => !lus(`Servir avec ${mot}.`).includes(a)).map((a) => `${mot} : ${a}`))), [])
  const cas: [string, Allergene[]][] = [
    ["Parsemer de cacahuètes", ["arachides"]],
    ["Sprinkle with roasted peanuts", ["arachides"]],
    ["une cuillère de tahini", ["sesame"]],
    ["quelques noix de cajou", ["fruits_a_coque"]],
    ["sauter les crevettes", ["crustaces", "sulfites"]],
    ["arroser de sauce soja", ["gluten", "soja"]],
    ["des dés de céleri", ["celeri"]],
    ["une pointe de moutarde", ["moutarde", "sulfites"]],
    ["farine de lupin", ["lupin"]],
    ["des moules marinières", ["mollusques"]],
    ["un filet de cabillaud", ["poissons"]],
    ["battre les œufs", ["oeufs"]],
    ["un verre de vin", ["sulfites"]],
    ["une noix de beurre", ["lait"]],
    ["du pain", ["gluten"]],
    ["Poulet croquant 🥜", ["arachides"]],
  ]
  assert.deepEqual(ecarts(cas), [])
})

test("an expression that only contains an allergen's word is not that allergen", () => {
  const cas: [string, Allergene[]][] = [
    ["lait de coco", []],
    ["crème de coco", []],
    ["noix de coco râpée", []],
    ["noix de muscade", []],
    ["beurre de cacahuète", ["arachides"]],
    ["beurre de cacao", []],
    ["haricots beurre", []],
    ["beurre noisette", ["lait"]],
    ["lait d'amande", ["fruits_a_coque"]],
    ["former des boulettes de la taille d'une noix", []],
    ["farine de riz", []],
    ["nouilles de riz", []],
    ["sucre semoule", []],
    ["tagliatelles de courgettes", []],
    ["pâté de campagne", []],
    ["du blé noir", []],
    ["beurrer un moule de 26 cm", ["lait"]],
    ["garder dans un lieu sec, au lieu du frigo", []],
    ["porter à gros bouillons", []],
    ["tailler en julienne", []],
    ["laitue, butternut et patates douces", []],
    ["œufs de truite", ["poissons"]],
    ["coconut milk and nutmeg", []],
  ]
  assert.deepEqual(ecarts(cas), [])
  // l'expression ne couvre que ses propres mots
  assert.deepEqual(manques("lait", ["lait de coco et lait", "lait de coco, crème", "beurre de cacahuète et beurre", "lait ; coco"]), [])
  assert.deepEqual(manques("fruits_a_coque", ["noix de coco et de cajou", "noix de muscade et noix", "noix, coco râpée"]), [])
  assert.deepEqual(manques("mollusques", ["un moule et des moules", "une moule", "moules à la crème"]), [])
  assert.deepEqual(manques("poissons", ["dans un lieu noir", "un filet de lieu"]), [])
  assert.deepEqual(manques("lait", ["crème végétale", "margarine", "lait sans lactose"]), [])
})

test("a family's expression never hides the allergen of a word it contains, except the ones known one by one", () => {
  const { termes } = lexiqueDe(reel)
  const allergenes = (mots: string[]) => termes.get(mots.join(" "))?.allergenes ?? []
  const perdus = FAMILLES.flatMap(({ mots }) => mots).flatMap((mot) => {
    const cle = cleDe(mot).split(" ")
    const siens = new Set(allergenes(cle))
    const parties = cle.flatMap((_, i) => cle.slice(i).map((_, n) => cle.slice(i, i + n + 1))).filter((p) => p.length < cle.length)
    return parties.some((p) => [...allergenes(p)].some((a) => !siens.has(a))) ? [mot] : []
  })
  assert.deepEqual(perdus.sort(), ["amande de mer", "bean curd", "brillat-savarin", "brochet au bleu", "carpe au bleu", "crabe bleu", "homard bleu", "poisson bleu", "pouligny-saint-pierre", "rice pudding", "sauce burger", "sauce nem", "sauce pour nems", "thon bleu", "truite au bleu", "vin du mâconnais", "vin mâconnais"])
})

test("a negation clears a word only when it clearly bears on it", () => {
  const clairs = [
    "sans cacahuètes",
    "Nouilles sautées sans cacahuètes.",
    "Pad thaï sans cacahuètes",
    "sans aucune cacahuète",
    "sans aucune trace d'arachide",
    "sans sel ni cacahuètes",
    "sans cacahuètes ni sésame",
    "sans cacahuètes et sans noix",
    "sans cacahuètes, avec des graines de courge",
    "(sans cacahuètes)",
    "peanut-free",
    "without peanuts",
  ]
  assert.deepEqual(vus("arachides", clairs), [])
  const douteux = [
    "sans oublier les cacahuètes",
    "sans trop de cacahuètes",
    "sans les cacahuètes",
    "sans cacahuètes entières",
    "sans cacahuètes au début",
    "sans cacahuètes pour Lina",
    "sans cacahuètes si allergie",
    "sans cacahuètes (sauf en garniture)",
    "sans cacahuètes ?",
    "avec ou sans cacahuètes",
    "aussi bon sans cacahuètes",
    "peut se faire sans cacahuètes",
    "pas sans cacahuètes",
    "sans attendre, ajouter les cacahuètes",
    "sans sel, cacahuètes grillées",
    "Poêler sans. Cacahuètes à la fin",
    "sans cacahuètes, puis ajouter les cacahuètes",
    "sans gluten, cacahuètes",
    "pas de cacahuètes tout de suite",
    "ne contient pas de cacahuètes",
    "peut contenir des traces de cacahuètes",
    "cacahuètes sans sel",
    "peanuts, free-range chicken",
  ]
  assert.deepEqual(manques("arachides", douteux), [])
  // le nom de l'allergène nié après un produit vaut pour lui, et pour cet allergène seulement
  assert.deepEqual(vus("lait", ["sans produits laitiers", "sans aucun produit laitier"]), [])
  assert.deepEqual(vus("gluten", ["pain sans gluten", "pâtes sans gluten", "sauce soja sans gluten"]), [])
  assert.deepEqual(manques("gluten", ["pain, sans gluten", "farine de blé sans gluten", "pain sans gluten et pain", "pain sans sel", "pain avec ou sans gluten"]), [])
  assert.deepEqual(lus("sauce soja sans gluten"), ["soja"])
  assert.deepEqual(lus("mayonnaise sans œuf"), ["moutarde"])
})

test("each text of the menu blocks the dish and says the word, every place to fix and what to do", () => {
  const lina = avec(personne("Léo"), personne("Lina", { allergenes: ["arachides"] }))
  const erreur = (ou: string, recette = "Dinde au riz") => [`[allergene] arachides : « cacahuètes » ${ou} (${recette}) — Lina. Écarte cette recette, ou corrige-la : retire l'aliment, pas seulement le mot ; si c'est autre chose, écris son nom complet`]
  const de = (over: object) => errs(menu({ plats: [plat(over)] }), "[allergene]", lina)
  const mot = "avec des cacahuètes"
  assert.deepEqual(de({}), [])
  assert.deepEqual(de({ nom: `Dinde ${mot}` }), erreur("dans le nom", `Dinde ${mot}`))
  assert.deepEqual(de({ description: mot }), erreur("dans la description"))
  assert.deepEqual(de({ cuisine: mot }), erreur("dans la cuisine"))
  assert.deepEqual(de({ jour_j: mot, rangement: mot }), erreur("dans le jour J, dans le rangement"))
  const session = [{ texte: "Couper", min: 5, pour: ["a"] }, { texte: "Autre plat", min: 5, pour: ["b"] }, { texte: `Servir ${mot}`, min: 5, pour: ["a"] }]
  assert.deepEqual(errs(menu({ session }), "[allergene]", lina), erreur("à l'étape 2"))
  const r = check(menu({ session }), lina)
  assert.equal(r.errors.find((e) => e.code === "allergene")?.bloquante, true)
  // personne d'allergique : rien à dire
  assert.deepEqual(errs(menu({ session }), "[allergene]", avec(personne("Léo"))), [])
})

test("an allergen already carried by an ingredient is said once, by the ingredient; the page and the card list the written ones too", () => {
  const recette = { nom: "Poulet satay", ingredients: [{ nom: "beurre de cacahuète", qte: 50, unite: "g" }], etapes: [{ texte: "Ajouter les cacahuètes et le tahini" }] }
  const lina = personne("Lina", { allergenes: ["arachides", "sesame"] })
  assert.deepEqual(alertes(recette, [lina], reel), ["allergie de Lina : arachides (beurre de cacahuète)", "allergie de Lina : sésame (« tahini » à l'étape 1)"])
  assert.deepEqual(etiquettes(recette, reel).allergenes, ["arachides", "sesame"])
})

test("the juice of a lemon or diced ham made from the recipe's own ingredient is not the packaged item", () => {
  const r = (nom: string, texte: string) => allergenesDesTextes({ ingredients: [{ nom, qte: 1, unite: "piece" }], etapes: [{ texte }] }, reel).map((x) => x.allergene)
  assert.deepEqual(r("citron", "Verser le jus de citron"), [])
  assert.deepEqual(r("riz basmati", "Verser le jus de citron"), ["sulfites"])
  assert.deepEqual(r("jambon blanc", "Couper le jambon en dés"), [])
  assert.deepEqual(r("riz basmati", "Ajouter le jambon en dés"), ["celeri"])
})

test("a learned ingredient's own name is read, and it never hides a word: nobody checked its allergens", () => {
  const appris: Catalog = { ...reel, "sauce aux cacahuètes": { cat: "sauce", unite: "g", prix: 10, rayon: "Épicerie", appris: true } }
  const [x] = allergenesDesTextes({ ingredients: [{ nom: "sauce aux cacahuètes", qte: 30, unite: "g" }] }, appris)
  assert.deepEqual([x.allergene, x.mot, x.ou.map((o) => o.fr)], ["arachides", "cacahuètes", ["dans les ingrédients"]])
  assert.deepEqual(lus("un peu de sauce aux cacahuètes", appris), ["arachides"])
  // le catalogue grandit en mémoire pendant que le serveur tourne : ses nouveaux alias comptent aussitôt
  appris["beurre de cacahuète"] = { ...appris["beurre de cacahuète"], alias: ["zorglub"] }
  assert.deepEqual(lus("du zorglub", appris), ["arachides"])
})

test("the verified items whose name hides an allergen's word are known one by one: a new one is a decision", () => {
  const caches = Object.entries(reel).flatMap(([cle, it]) =>
    [cle, ...(it.alias ?? [])].filter((nom) => {
      const mots = nom.split(/[\s'’]+/)
      const parties = mots.flatMap((_, i) => mots.slice(i).map((_, n) => mots.slice(i, i + n + 1))).filter((p) => p.length < mots.length)
      return parties.some((p) => lus(p.join(" ")).some((a) => !it.allergenes?.includes(a)))
    }),
  )
  assert.deepEqual(caches.sort((a, b) => a.localeCompare(b, "fr")), [
    "ail semoule", "beurre d'arachide", "beurre de cacahuète", "courge spaghetti", "crème de coco", "germes de soja", "lait de coco", "noix de coco râpée", "noix de muscade", "noix de Saint-Jacques", "nouilles de riz",
    "pâte d'arachide", "pâte de curry", "pâte de curry rouge", "pâte de curry vert", "pâtes de riz", "pomme pour tarte", "pousse de soja", "pousses de soja", "semoule de maïs", "vermicelles de riz", "vinaigre de riz", "wok de légumes surgelé",
  ])
})

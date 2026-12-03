import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { catalogLines, itemErrors, lookup, searchCiqual, toUnit } from "./catalogue.ts"
import { norm } from "./commun.ts"
import { shopping } from "./courses.ts"
import { catalog, ciqual, data, errs, food, menu, plat } from "./fixtures.ts"
import { correspondances } from "./regimes.ts"
import { ALLERGENES, ANIMAUX } from "./types.ts"
import type { Catalog, Foyer, Item, Reference } from "./types.ts"

test("catalogue errors: unknown, incompatible units, spoon outside pantry, invalid item", () => {
  const withLine = (nom: string, qte: number, unite: string, d = data()) =>
    errs(menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom, qte, unite }] })] }), "[catalogue]", d)
  assert.equal(withLine("sriracha", 10, "g").length, 1)
  assert.equal(withLine("courgette", 100, "ml").length, 1)
  assert.equal(withLine("courgette", 2, "piece").length, 1)
  assert.equal(withLine("citron", 1, "cs").length, 1)
  assert.equal(withLine("Huile d’Olive", 2, "cs").length, 0)
  const broken = data({
    catalog: {
      ...catalog,
      mystère: { cat: "legume", unite: "g", rayon: "Frais" } as Item,
      typo: { cat: "legumes", unite: "g", prix: 1, rayon: "Frais" },
      egare: { cat: "legume", unite: "g", prix: 1, rayon: "Jardinerie" },
    },
  })
  assert.equal(withLine("mystère", 100, "g", broken).length, 1)
  assert.equal(withLine("typo", 100, "g", broken).length, 1)
  assert.match(withLine("egare", 100, "g", broken).join(), /rayon "Jardinerie" inconnu/)
})

test("piece quantities convert through poids_piece", () => {
  assert.equal(toUnit({ nom: "oignon", qte: 1, unite: "piece" }, catalog["oignon"]), 150)
  assert.equal(toUnit({ nom: "pain burger", qte: 150, unite: "g" }, catalog["pain burger"]), 2)
  // seul légume : 150 g + 1 pièce = 300 g → 0,75 portion/pers ; sans conversion 0,375 serait hors fourchette
  const onions = plat({
    ingredients: [
      { nom: "filet de dinde", qte: 260, unite: "g" },
      { nom: "riz basmati", qte: 160, unite: "g" },
      { nom: "oignon", qte: 150, unite: "g" },
      { nom: "oignon", qte: 1, unite: "piece" },
    ],
  })
  assert.deepEqual(errs(menu({ plats: [onions] }), "[portions]"), [])
})

test("real data files are coherent", async () => {
  const { readFileSync } = await import("node:fs")
  const read = (p: string) => JSON.parse(readFileSync(new URL(p, import.meta.url), "utf8"))
  const cat: Catalog = read("../data/ingredients.json")
  const ref: Reference = read("../data/reference.json")
  const home: Foyer = read("../data/foyer.json")
  assert.deepEqual(Object.entries(cat).flatMap(([k, it]) => itemErrors(k, it, ref)), [])
  const keys = Object.keys(cat).map(norm)
  assert.equal(new Set(keys).size, keys.length)
  assert.ok(ref.co2.faible < ref.co2.eleve)
  assert.equal(new Set(home.cuisines.map(norm)).size, home.cuisines.length)
  const table = read("../data/ciqual.json")
  const unmapped = Object.entries(cat).filter(([, it]) => !it.ciqual || table[it.ciqual]?.nom !== it.ciqual_nom).map(([k]) => k)
  assert.deepEqual(unmapped, [])
  const names = Object.entries(cat).flatMap(([k, it]) => [k, ...(it.alias ?? [])]).map(norm)
  assert.equal(new Set(names).size, names.length)
  const allowNull: Record<string, string[]> = {
    câpres: ["kcal"],
    "levure chimique": ["sel"],
    polenta: ["ags"],
    "tomates séchées": ["kcal"],
    "vinaigre de cidre": ["kcal"],
    "vinaigre de vin rouge": ["ags"],
    freekeh: ["ags"],
    cardamome: ["ags"],
    estragon: ["kcal", "lipides"],
  }
  const holes = Object.entries(cat).flatMap(([k, it]) =>
    (["kcal", "lipides", "ags", "sel"] as const).filter((n) => table[it.ciqual!][n] === null && !allowNull[k]?.includes(n)).map((n) => `${k}:${n}`),
  )
  assert.deepEqual(holes, [])
  const inert = [...home.exclus, ...home.a_eviter].filter((t) => correspondances(t, cat).length === 0)
  assert.deepEqual(inert, [])
})

type Regle = (ok: boolean, nom: string, what: string) => unknown

const MER = ["poissons", "crustaces", "mollusques"]
const liste = (xs: readonly string[] | undefined, known: readonly string[]) => xs === undefined || (xs.length > 0 && new Set(xs).size === xs.length && xs.every((x) => known.includes(x)))

const allergenesDe = (it: Catalog[string]): string[] => it.allergenes ?? []
const originesDe = (it: Catalog[string]): string[] => it.animal ?? []

const LAITAGE = (a: string[], an: string[]) => an.includes("lait") && a.includes("lait")
const VIANDE = (_a: string[], an: string[]) => an.includes("viande")
const REGLES_CATEGORIE: Record<string, [(a: string[], an: string[]) => boolean, string]> = {
  viande: [VIANDE, "viande sans origine viande"],
  viande_os: [VIANDE, "viande sans origine viande"],
  poisson: [(a, an) => an.includes("poisson") && a.some((x) => MER.includes(x)), "poisson sans origine ni allergène de la mer"],
  fromage: [LAITAGE, "laitage sans lait"],
  laitier: [LAITAGE, "laitage sans lait"],
  oeuf: [(a, an) => an.includes("oeuf") && a.includes("oeufs"), "œuf sans oeuf"],
}

function regleCategorie(nom: string, it: Catalog[string], rule: Regle) {
  const [a, an] = [allergenesDe(it), originesDe(it)]
  const regle = REGLES_CATEGORIE[it.cat]
  if (regle) rule(regle[0](a, an), nom, regle[1])
  if (an.includes("porc")) rule(VIANDE(a, an), nom, "porc sans viande")
}

function regleAccordAllergeneOrigine(nom: string, it: Catalog[string], rule: Regle) {
  const [a, an] = [allergenesDe(it), originesDe(it)]
  // un allergène lait, œuf ou de la mer est aussi une origine animale, et inversement
  rule(a.includes("lait") === an.includes("lait"), nom, "lait : allergène et origine discordants")
  rule(a.includes("oeufs") === an.includes("oeuf"), nom, "œuf : allergène et origine discordants")
  rule(a.some((x) => MER.includes(x)) === an.includes("poisson"), nom, "mer : allergène et origine discordants")
}

function reglesParArticle(nom: string, it: Catalog[string], rule: Regle) {
  rule(liste(it.allergenes, ALLERGENES), nom, `allergenes ${it.allergenes}`)
  rule(liste(it.animal, ANIMAUX), nom, `animal ${it.animal}`)
  rule(it.piquant === undefined || it.piquant === true, nom, `piquant ${it.piquant}`)
  regleCategorie(nom, it, rule)
  regleAccordAllergeneOrigine(nom, it, rule)
}

const declare = (cat: Catalog, nom: string, v: string) => [...allergenesDe(cat[nom] ?? {}), ...originesDe(cat[nom] ?? {})].includes(v)

function reglesAttendues(cat: Catalog, rule: Regle) {
  for (const [nom, vs] of Object.entries(ATTENDUS)) for (const v of vs) rule(declare(cat, nom, v), nom, `${v} manquant`)
  // des tagliatelles sont aux œufs, les autres pâtes sèches non
  rule(lookup(cat, "tagliatelle")?.[0] === "tagliatelles", "tagliatelle", "rattachée aux pâtes sans œufs")
  reglesPiquant(cat, rule)
}

function reglesPiquant(cat: Catalog, rule: Regle) {
  for (const nom of ["noix de coco râpée", "pignon de pin"]) rule(!cat[nom].allergenes?.some((x) => x === "fruits_a_coque"), nom, "pas un fruit à coque au sens UE")
  for (const nom of ["piment d'Espelette", "harissa"]) rule(cat[nom].piquant === true, nom, "pique")
  for (const nom of ["poivre", "sel"]) rule(cat[nom].piquant === undefined, nom, "ne pique pas")
}

// les trous du filtre par mots vus au test utilisateur, et des allergènes cachés
const ATTENDUS: Record<string, string[]> = {
  cacahuète: ["arachides"],
  "noix de cajou": ["fruits_a_coque"],
  "lardon fumé": ["viande", "porc"],
  "jambon blanc": ["porc"],
  chorizo: ["porc", "soja"],
  "bouillon de volaille": ["viande", "gluten"],
  "fond de veau": ["viande"],
  "sauce soja": ["soja", "gluten"],
  mayonnaise: ["oeufs", "moutarde"],
  "vinaigre de vin rouge": ["sulfites"],
  "abricot sec": ["sulfites"],
  tahini: ["sesame"],
  pesto: ["fruits_a_coque", "lait", "oeufs"],
  "sauce nuoc-mâm": ["poissons"],
  miel: ["miel"],
  // relecture des étiquettes : dans le doute, exclure trop plutôt que pas assez
  "pain burger": ["oeufs", "lait"],
  "feuilles de lasagne": ["oeufs"],
  béchamel: ["gluten"],
  surimi: ["lait", "mollusques"],
  "curry en poudre": ["moutarde"],
  "ras el hanout": ["moutarde"],
  "crevette crue": ["sulfites"],
  "crevette cuite": ["sulfites"],
  "tomates séchées": ["sulfites"],
  "jus de citron": ["sulfites"],
  "raisin sec": ["sulfites"],
  "levure chimique": ["gluten"],
  "jambon en dés": ["celeri"],
  miso: ["gluten"],
  "cacao en poudre": ["soja"],
  "vinaigre de cidre": ["lait"],
  "poêlée de légumes surgelée": ["gluten", "lait"],
  "wok de légumes surgelé": ["gluten"],
  tagliatelles: ["gluten", "oeufs"],
}

test("catalogue allergens, animal origins and heat use known values and agree with the category", () => {
  const cat: Catalog = JSON.parse(readFileSync(new URL("../data/ingredients.json", import.meta.url), "utf8"))
  const wrong: string[] = []
  const rule: Regle = (ok, nom, what) => ok || wrong.push(`${nom} : ${what}`)
  for (const [nom, it] of Object.entries(cat)) reglesParArticle(nom, it, rule)
  reglesAttendues(cat, rule)
  assert.deepEqual(wrong, [])
})

test("spoons convert to the catalog unit", () => {
  assert.equal(toUnit({ nom: "huile d'olive", qte: 2, unite: "cs" }, catalog["huile d'olive"]), 30)
  assert.equal(toUnit({ nom: "crème", qte: 150, unite: "g" }, { cat: "laitier", unite: "ml", prix: 4, rayon: "Frais" }), 150)
  assert.equal(toUnit({ nom: "huile", qte: 92, unite: "g" }, { cat: "epice", unite: "ml", prix: 8, densite: 0.92, rayon: "Épicerie" }), 100)
  assert.equal(toUnit({ nom: "cumin", qte: 3, unite: "cc" }, catalog.cumin), 6)
  assert.equal(toUnit({ nom: "citron", qte: 1, unite: "cs" }, catalog.citron), null)
  const oil = shopping(menu({ plats: [plat({ ingredients: [{ nom: "huile d'olive", qte: 2, unite: "cs" }, { nom: "huile d'olive", qte: 100, unite: "ml" }] })] }), catalog)[0]
  assert.equal(oil.need, 130)
})

test("ciqual search matches every word at word start, generic names first", () => {
  const table = {
    "1": { ...food(20, 1, 3, 0.2, 3, 0), nom: "Aubergine, crue" },
    "2": { ...food(30, 1, 3, 2, 3, 0), nom: "Aubergine, cuite à la vapeur" },
    "3": { ...food(80, 2, 16, 0.1, 2, 0), nom: "Pomme de terre, sans peau, crue" },
    "4": { ...food(50, 0, 12, 0, 2, 0), nom: "Pomme, pulpe, crue" },
  }
  assert.deepEqual(searchCiqual(table, "aubergine").map(([code]) => code), ["1", "2"])
  assert.deepEqual(searchCiqual(table, "pomme crue").map(([code]) => code), ["4", "3"])
  assert.deepEqual(searchCiqual(table, "pom de ter").map(([code]) => code), ["3"])
  assert.deepEqual(searchCiqual(table, "terre pomme cuite").map(([code]) => code), [])
})

test("catalogue lines flag missing codes and name drift", () => {
  const cat: Catalog = {
    aubergine: { ...catalog.aubergine, ciqual: "a", ciqual_nom: "x" },
    "riz basmati": { ...catalog["riz basmati"], ciqual: "r", ciqual_nom: "Riz blanc, cru" },
    oignon: catalog.oignon,
  }
  const lines = catalogLines(cat, ciqual, "")
  assert.match(lines.find((l) => l.startsWith("aubergine")) ?? "", /a · x · 20 kcal/)
  assert.match(lines.find((l) => l.startsWith("riz basmati")) ?? "", /NOM CIQUAL DIFFÉRENT/)
  assert.match(lines.find((l) => l.startsWith("oignon")) ?? "", /SANS CODE CIQUAL/)
  assert.equal(catalogLines(cat, ciqual, "riz").length, 1)
  const approx = { aubergine: { ...cat.aubergine, ciqual_nom: "x", ciqual_note: "plus proche" } }
  assert.match(catalogLines(approx, ciqual, "")[0], /≈ plus proche/)
})

test("lookup stays right while the server teaches the catalog new items and aliases", () => {
  const it = (prix: number): Item => ({ prix, unite: "g", cat: "legume", rayon: "fruits et légumes" }) as Item
  const cat: Catalog = { tomate: { ...it(1), alias: ["tomates"] }, "tomate cerise": it(2) }
  assert.equal(lookup(cat, "Tomates")?.[0], "tomate")
  assert.equal(lookup(cat, "pomme"), undefined)
  cat.pomme = it(3)
  assert.equal(lookup(cat, "pommes")?.[0], undefined)
  assert.equal(lookup(cat, "Pomme")?.[0], "pomme")
  cat.pomme.alias = ["golden"]
  assert.equal(lookup(cat, "golden")?.[0], "pomme")
  cat.tomate = it(4)
  assert.equal(lookup(cat, "tomates"), undefined)
  assert.equal(lookup(cat, "tomate")?.[1].prix, 4)
  delete cat["tomate cerise"]
  assert.equal(lookup(cat, "tomate cerise"), undefined)
})

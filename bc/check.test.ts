import { test } from "node:test"
import assert from "node:assert/strict"
import { effective } from "./catalogue.ts"
import { check } from "./check.ts"
import { amount } from "./courses.ts"
import { catalog, data, errs, foyer, menu, plat, reference, roast, warns } from "./fixtures.ts"
import type { Catalog, Menu, Plat, Prep } from "./types.ts"
import { enClair } from "./problemes.ts"

test("the CLI household's exclusions still block, in a prep too, and its avoided terms warn", () => {
  const sauce: Prep = {
    id: "sauce",
    nom: "Sauce verte",
    frigo_jours: 3,
    congelable: false,
    ingredients: [{ nom: "coriandre", qte: 20, unite: "g" }],
    repartition: { a: 1 },
  }
  assert.deepEqual(errs(menu({ preparations: [sauce] }), "[exclu]"), ["[exclu] Sauce verte : coriandre — le foyer ne mange pas coriandre"])
  const fish = plat({ ingredients: [{ nom: "saumon", qte: 260, unite: "g" }, ...plat().ingredients.slice(1)] })
  assert.deepEqual(warns(menu({ plats: [fish] }), "[à éviter]"), ["[à éviter] Dinde au riz : saumon — le foyer préfère éviter poisson"])
  assert.equal(errs(menu({ plats: [fish] }), "[exclu]").length, 0)
})

test("portion ranges: too much meat errors, missing starch only warns, pantry rice counts", () => {
  const beef = plat({
    ingredients: [
      { nom: "bœuf haché 15 %", qte: 600, unite: "g" },
      { nom: "riz basmati", qte: 160, unite: "g" },
      { nom: "aubergine", qte: 400, unite: "g" },
    ],
  })
  assert.match(errs(menu({ plats: [beef] }), "[portions]").join(), /proteine 2,31/)
  const noStarch = plat({ ingredients: [plat().ingredients[0], plat().ingredients[2]] })
  assert.deepEqual(errs(menu({ plats: [noStarch] }), "[portions]"), [])
  assert.equal(warns(menu({ plats: [noStarch] }), "[portions]").length, 1)
  const pantryRice = plat({
    ingredients: [plat().ingredients[0], { nom: "riz rond", qte: 160, unite: "g" }, plat().ingredients[2]],
  })
  assert.deepEqual(errs(menu({ plats: [pantryRice] }), "[portions]"), [])
  assert.deepEqual(warns(menu({ plats: [pantryRice] }), "[portions]"), [])
  assert.equal(errs(menu({ plats: [plat({ portions: 0 })] }), "[schéma]").length, 1)
})

test("meat stretched with legumes errors; a real portion, legumes alone or meat alone pass", () => {
  const d = data({
    catalog: {
      ...catalog,
      lentilles: { cat: "legumineuse_cuite", unite: "g", prix: 3, rayon: "Épicerie" },
      chorizo: { cat: "viande", unite: "g", prix: 15, rayon: "Charcuterie" },
    },
    reference: { ...reference, groupes: { ...reference.groupes, proteine: { ...reference.groupes.proteine, ref: { ...reference.groupes.proteine.ref, legumineuse_cuite: 180 } } } },
  })
  const avec = (boeuf: number, lentilles: number) =>
    plat({
      ingredients: [
        ...(boeuf ? [{ nom: "bœuf haché 15 %", qte: boeuf, unite: "g" as const }] : []),
        ...(lentilles ? [{ nom: "lentilles", qte: lentilles, unite: "g" as const }] : []),
        ...plat().ingredients.slice(1),
      ],
    })
  // lasagnes de la semaine du 26 octobre : 50 g de bœuf par part, le reste en lentilles
  assert.deepEqual(errs(menu({ plats: [avec(100, 160)] }), "[portions] Dinde au riz : viande", d), [
    "[portions] Dinde au riz : viande ou poisson 0,38 portion/pers coupée de légumineuses (min 0,75, ou sans viande)",
  ])
  assert.deepEqual(errs(menu({ plats: [avec(220, 100)] }), "[portions] Dinde au riz : viande", d), [])
  assert.deepEqual(errs(menu({ plats: [avec(0, 300)] }), "[portions] Dinde au riz : viande", d), [])
  assert.deepEqual(errs(menu({ plats: [avec(100, 0)] }), "[portions] Dinde au riz : viande", d), [])
  // le chorizo parfume des lentilles, il n'en est pas la viande
  const chorizo = plat({ ingredients: [{ nom: "chorizo", qte: 40, unite: "g" }, { nom: "lentilles", qte: 300, unite: "g" }, ...plat().ingredients.slice(1)] })
  assert.deepEqual(errs(menu({ plats: [chorizo] }), "[portions] Dinde au riz : viande", d), [])
})

test("prep lines reach dishes by their share", () => {
  const a = plat({ ingredients: [] })
  const m = menu({ plats: [a, plat({ id: "b", cuisine: "indienne", ingredients: [] })], preparations: [roast({ a: 0.6, b: 0.4 })] })
  assert.deepEqual(effective(m, a), [{ nom: "aubergine", qte: 600, unite: "g" }])
})

test("repartition sums tolerate float error but reject overflow and unknown targets", () => {
  const four = ["a", "b", "c", "d"].map((id, i) => plat({ id, nom: `Plat ${id}`, cuisine: foyer.cuisines[i] }))
  const base = { plats: four, params: { portions: 8, plats: 4, budget: 100 } }
  const r = check(menu({ ...base, preparations: [roast({ a: 0.4, b: 0.3, c: 0.2, d: 0.1 })] }), data())
  assert.deepEqual([...r.errors, ...r.warnings].map(enClair).filter((s) => s.includes("répartition")), [])
  assert.equal(errs(menu({ ...base, preparations: [roast({ a: 0.6, b: 0.6 })] }), "[structure]").length, 1)
  assert.equal(errs(menu({ ...base, preparations: [roast({ a: 0.5, roti: 0.5 })] }), "[structure]").length, 1)
})

test("a shopping row lists the recipe(s) it feeds, in their own quantity (prep split or direct use)", () => {
  const a = plat({ ingredients: [] })
  const b = plat({ id: "b", nom: "Curry de légumes", cuisine: "indienne", ingredients: [] })
  const m = menu({ plats: [a, b], preparations: [roast({ a: 0.6, b: 0.4 })] })
  const row = check(m, data()).courses.find((c) => c.nom === "aubergine")
  assert.deepEqual(row?.recettes, [
    { recette: "Dinde au riz", quantite: amount(600, data().catalog.aubergine) },
    { recette: "Curry de légumes", quantite: amount(400, data().catalog.aubergine) },
  ])
})

test("structure: portions total, dish count, duplicate cuisine, imposed dish, ids and days", () => {
  assert.equal(errs(menu({ params: { portions: 4, plats: 1, budget: 100 } }), "[structure]").length, 1)
  assert.equal(errs(menu({ params: { portions: 2, plats: 2, budget: 100 } }), "[structure]").length, 1)
  const two = { portions: 4, plats: 2, budget: 100 }
  // deux plats de la même cuisine : une alerte, plus une erreur (un amateur de cuisine marocaine n'en a qu'une)
  assert.equal(errs(menu({ params: two, plats: [plat(), plat({ id: "b", nom: "Autre" })] }), "[structure]").length, 0)
  assert.deepEqual(warns(menu({ params: two, plats: [plat(), plat({ id: "b", nom: "Autre" })] }), "[variété]"), ["[variété] cuisine en double : levantine"])
  assert.equal(errs(menu({ params: two, plats: [plat(), plat({ nom: "Autre", cuisine: "indienne" })] }), "[structure]").length, 1)
  const burger = { portions: 2, plats: 1, budget: 100, imposes: ["burger"] }
  assert.equal(errs(menu({ params: burger }), "[structure]").length, 1)
  assert.equal(errs(menu({ params: burger, plats: [plat({ nom: "Burgers de dinde" })] }), "[structure]").length, 0)
  assert.equal(errs(menu({ plats: [plat({ jours: [] })] }), "[schéma]").length, 1)
  assert.equal(errs(menu({ plats: [plat({ jours: undefined as unknown as number[] })] }), "[schéma]").length, 1)
  assert.equal(warns(menu({ plats: [plat({ cuisine: "martienne" })] }), "[structure]").length, 1)
})

test("history: recent same dish errors unless never cooked; older weeks are free", () => {
  const hist = (semaine: string, nom: string, fait?: boolean): Menu => ({
    semaine,
    params: { portions: 2, plats: 1, budget: 0 },
    plats: [{ nom, cuisine: "levantine", fait } as Plat],
  })
  const empty = (semaine: string): Menu => ({ semaine, params: { portions: 0, plats: 0, budget: 0 }, plats: [] })
  const run = (history: Menu[]) => errs(menu(), "[historique]", data({ history }))
  assert.equal(run([empty("2026-W38"), hist("2026-W39", "Dinde au Riz ")]).length, 1)
  assert.equal(run([hist("2026-W39", "Dinde au riz", false)]).length, 0)
  assert.equal(run([hist("2026-W36", "Dinde au riz"), empty("2026-W38"), empty("2026-W39")]).length, 0)
})

test("budget excludes pantry and errors only above the limit", () => {
  const withRice = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "riz rond", qte: 100, unite: "g" }] })] })
  // dinde 1×500 g à 16 €/kg = 8 ; riz 1 kg à 3 = 3 ; aubergine 2 pièces = 600 g à 3,5 = 2,1 → 13,10
  assert.equal(check(withRice, data()).paid, 13.1)
  assert.equal(errs(menu({ params: { portions: 2, plats: 1, budget: 13.1 } }), "[budget]").length, 0)
  assert.equal(errs(menu({ params: { portions: 2, plats: 1, budget: 13.09 } }), "[budget]").length, 1)
})

test("conservation: late days need freezing, prep freshness follows its dishes", () => {
  assert.equal(errs(menu({ plats: [plat({ jours: [1, 4] })] }), "[conservation]").length, 1)
  assert.deepEqual(errs(menu({ plats: [plat({ jours: [4], congelable: true })] }), "[conservation]"), [])
  assert.equal(errs(menu({ plats: [plat({ frigo_jours: 6, jours: [1] })] }), "[conservation]").length, 1)
  const sauce: Prep = { ...roast({ a: 1 }), congelable: false }
  assert.equal(errs(menu({ plats: [plat({ jours: [5], congelable: true })], preparations: [sauce] }), "[conservation]").length, 1)
})

test("a dish cooked on its own evening keeps from that day, is never served before, and its steps are not added to the session", () => {
  const raclette = plat({ jours: [5, 6], repas: ["soir", "midi"], jour_cuisson: 5 })
  assert.deepEqual(errs(menu({ plats: [raclette] }), "[conservation]"), [])
  assert.equal(check(menu({ plats: [raclette] }), data()).planning.every((j) => j.repas.every((r) => !r.congele)), true)
  assert.deepEqual(errs(menu({ plats: [{ ...raclette, jours: [5, 5], repas: ["midi", "soir"] }] }), "[conservation]"), [
    "[conservation] Dinde au riz : servi vendredi mais cuisiné vendredi soir",
  ])
  assert.equal(errs(menu({ plats: [{ ...raclette, jours: [4, 5] }] }), "[conservation]").length, 2)
  const deux = menu({ params: { portions: 4, plats: 2, budget: 100 }, plats: [plat({ jour_cuisson: 2, jours: [2] }), plat({ id: "b", jours: [1] })] })
  assert.equal(check({ ...deux, session: [{ texte: "x", min: 200, pour: ["a"] }, { texte: "y", min: 200, pour: ["b"] }] }, data()).session_min, 200)
})

test("session length and targets", () => {
  assert.equal(errs(menu({ session: [{ texte: "x", min: 250, pour: ["a"] }] }), "[session]").length, 1)
  assert.equal(errs(menu({ session: [{ texte: "x", min: 60, pour: ["zz"] }] }), "[session]").length, 1)
  assert.equal(warns(menu({ session: [{ texte: "x", min: 60, pour: [] }] }), "[session]").length, 1)
})

test("the split lists only what several recipes or dishes share, and spoon-measured pantry items", () => {
  const m = menu({ plats: [plat({ ingredients: [...plat().ingredients, { nom: "huile d'olive", qte: 2, unite: "cs" }] })] })
  const out = check(m, data()).out
  // une seule recette, un seul plat : rien à mettre de côté
  assert.doesNotMatch(out, /RÉPARTITION/)
  assert.match(out, /PLACARD.*huile d'olive/)
})

test("prep shares are spelled out in grams per dish", () => {
  const m = menu({ plats: [plat({ ingredients: plat().ingredients.slice(0, 2) }), plat({ id: "b", nom: "Autre", cuisine: "indienne", ingredients: plat().ingredients.slice(0, 2) })], params: { portions: 4, plats: 2, budget: 100 }, preparations: [roast({ a: 0.6, b: 0.4 })] })
  assert.match(check(m, data()).out, /aubergine : 1000 g \(~3 ¼ pièces\) → Légumes rôtis 1000 g \(~3 ¼ pièces\) \[Dinde au riz 600 g \(~2 pièces\), Autre 400 g \(~1 ¼ pièce\)\]/)
})

test("freezer plan per eating day and weekly planning with meals", () => {
  const m = menu({ params: { portions: 4, plats: 1, budget: 100 }, plats: [plat({ portions: 4, jours: [1, 4], repas: ["midi", "soir"], congelable: true })] })
  const out = check(m, data()).out
  assert.match(out, /Dinde au riz : 2 portions pour jeudi soir → sortir mercredi soir/)
  assert.doesNotMatch(out, /portions pour lundi → congeler/)
  assert.match(out, /Lun : midi Dinde au riz \(frigo\)/)
  assert.match(out, /Jeu : soir Dinde au riz \(congélo\)/)
})

test("two meals on the same frozen day are one freezer line", () => {
  const m = menu({ params: { portions: 4, plats: 1, budget: 100 }, plats: [plat({ portions: 4, jours: [5, 5], congelable: true })] })
  assert.equal(check(m, data()).out.match(/4 portions pour vendredi/g)?.length, 1)
})

test("session steps may only mention ingredients of their recipes", () => {
  const step = (texte: string) => menu({ session: [{ texte, min: 60, pour: ["a"] }] })
  const mentions = (m: Menu) => check(m, data({ reference: { ...reference, libres: ["huile d'olive"] } })).warnings.map(enClair).filter((w) => w.startsWith("[session]") && w.includes("mentionne"))
  assert.equal(warns(step("Mariner la dinde avec 2 cs d'huile d'olive"), "[session]").filter((w) => w.includes("huile d'olive")).length, 1)
  assert.deepEqual(mentions(step("Mariner la dinde avec 2 cs d'huile d'olive")), [])
  assert.deepEqual(mentions(step("Rôtir 3 aubergines et cuire le riz basmati")), [])
  assert.equal(mentions(step("Ajouter 1 citron")).length, 1)
})

test("step mentions handle plurals on every word of a name", () => {
  const cat = { ...catalog, "oignon rouge": { ...catalog.oignon } }
  const m = menu({
    plats: [plat({ ingredients: [...plat().ingredients, { nom: "oignon rouge", qte: 300, unite: "g" }] })],
    session: [{ texte: "Émincer 2 oignons rouges", min: 60, pour: ["a"] }],
  })
  assert.deepEqual(check(m, data({ catalog: cat })).warnings.map(enClair).filter((w) => w.includes("mentionne")), [])
})

test("step mentions ignore look-alike words and generic names of the recipe's own ingredients", () => {
  const cat: Catalog = {
    ...catalog,
    "oignon rouge": { ...catalog.oignon },
    "riz blanc": { ...catalog["riz rond"], alias: ["riz"] },
    "maïs doux": { cat: "legume", unite: "piece", prix: 1, poids_piece: 140, rayon: "Épicerie", alias: ["maïs"] },
    "bouillon de légumes": { cat: "epice", unite: "piece", prix: 0.15, rayon: "Épicerie", placard: true, alias: ["bouillon"] },
    moule: { cat: "poisson", unite: "g", prix: 6, rayon: "Poissonnerie" },
    carotte: { cat: "legume", unite: "g", prix: 1.8, rayon: "Fruits et légumes" },
  }
  const m = menu({
    plats: [plat({ ingredients: [...plat().ingredients, { nom: "oignon rouge", qte: 150, unite: "g" }] })],
    session: [
      { texte: "Porter à frémissement, sans gros bouillons", min: 5, pour: ["a"] },
      { texte: "Égrainer le riz à la fourchette", min: 5, pour: ["a"] },
      { texte: "Ajouter l'oignon émincé", min: 5, pour: ["a"] },
      { texte: "Cuire 12 minutes, mais garder du croquant", min: 12, pour: ["a"] },
      { texte: "Râper 1 carotte", min: 5, pour: ["a"] },
      { texte: "Beurrer un moule de 26 cm", min: 2, pour: ["a"] },
    ],
  })
  const r = check(m, data({ catalog: cat }))
  assert.deepEqual(r.warnings.map(enClair).filter((w) => w.includes("mentionne")), ["[session] étape 5 (Dinde au riz) mentionne carotte, absent des recettes de l'étape"])
  // l'illustration de l'étape : l'ingrédient de la recette que désigne le nom générique, rien pour un mot sosie ni un ingrédient absent
  assert.deepEqual(r.ingredients_etapes, [[], ["riz basmati"], ["oignon rouge"], [], [], []])
})

test("step mentions skip recipe names and match a plural alias to the recipe's singular ingredient", () => {
  const cat: Catalog = {
    ...catalog,
    abricot: { cat: "fruit", unite: "g", prix: 4, rayon: "Fruits et légumes", alias: ["abricots"] },
    "abricot sec": { cat: "fruit", unite: "g", prix: 12, rayon: "Épicerie", alias: ["abricots secs"] },
    "riz blanc": { ...catalog["riz rond"], alias: ["riz"] },
  }
  const poulet = plat({ nom: "Poulet aux abricots", ingredients: [{ nom: "filet de dinde", qte: 260, unite: "g" }, { nom: "abricot sec", qte: 80, unite: "g" }] })
  const autre = plat({ id: "b", nom: "Dinde au riz", cuisine: "indienne", ingredients: [{ nom: "aubergine", qte: 400, unite: "g" }] })
  const m = menu({
    plats: [poulet, autre],
    params: { portions: 4, plats: 2, budget: 100 },
    session: [
      { texte: "Pour le poulet, ajouter les abricots hachés", min: 5, pour: ["a"] },
      { texte: "Couper l'aubergine pendant que la dinde au riz repose", min: 5, pour: ["b"] },
    ],
  })
  assert.deepEqual(check(m, data({ catalog: cat })).warnings.map(enClair).filter((w) => w.includes("mentionne")), [])
})

test("step mentions still catch real strangers: generic names only cover ingredients that start with them, plurals and unaccented spellings count", () => {
  const cat: Catalog = {
    ...catalog,
    "riz blanc": { ...catalog["riz rond"], alias: ["riz"] },
    "vinaigre de riz": { cat: "condiment", unite: "ml", prix: 5, rayon: "Épicerie", placard: true },
    courge: { cat: "legume", unite: "g", prix: 2, rayon: "Fruits et légumes" },
    "magret de canard": { cat: "viande", unite: "g", prix: 25, rayon: "Boucherie", alias: ["magret"] },
    "crème fraîche": { cat: "laitier", unite: "g", prix: 4, rayon: "Crèmerie" },
  }
  const m = menu({
    plats: [plat({ ingredients: [{ nom: "filet de dinde", qte: 260, unite: "g" }, { nom: "vinaigre de riz", qte: 30, unite: "ml" }, { nom: "courgette", qte: 400, unite: "g" }] })],
    session: [
      { texte: "Cuire le riz 12 minutes", min: 12, pour: ["a"] },
      { texte: "Râper la courge", min: 5, pour: ["a"] },
      { texte: "Saisir 2 magrets", min: 8, pour: ["a"] },
      { texte: "Ajouter la creme fraiche", min: 2, pour: ["a"] },
    ],
  })
  assert.deepEqual(
    check(m, data({ catalog: cat })).warnings.map(enClair).filter((w) => w.includes("mentionne")).map((w) => w.replace(/ \(Dinde au riz\)/, "")),
    [
      "[session] étape 1 mentionne riz blanc, absent des recettes de l'étape",
      "[session] étape 2 mentionne courge, absent des recettes de l'étape",
      "[session] étape 3 mentionne magret de canard, absent des recettes de l'étape",
      "[session] étape 4 mentionne crème fraîche, absent des recettes de l'étape",
    ],
  )
})

test("history window counts calendar weeks, not files", () => {
  const hist = (semaine: string, nom: string): Menu => ({ semaine, params: { portions: 2, plats: 1, budget: 0 }, plats: [{ nom, cuisine: "levantine" } as Plat] })
  const home = { ...foyer, anti_repetition_semaines: 4 }
  const run = (semaine: string, history: Menu[]) => errs(menu({ semaine }), "[historique]", data({ foyer: home, history }))
  assert.equal(run("2026-W41", [hist("2026-W36", "Dinde au riz")]).length, 0)
  assert.equal(run("2026-W41", [hist("2026-W37", "Dinde au riz")]).length, 1)
  assert.equal(run("2027-W02", [hist("2026-W52", "Dinde au riz")]).length, 1)
})

test("a freezable prep served from the fridge past its shelf life goes to the freezer", () => {
  const m = menu({ plats: [plat({ jours: [3] })], preparations: [{ ...roast({ a: 1 }), frigo_jours: 2 }] })
  const r = check(m, data())
  assert.deepEqual(r.errors.map(enClair).filter((e) => e.startsWith("[conservation]")), [])
  assert.match(r.out, /Légumes rôtis \(portion Dinde au riz\) : mercredi → congeler après la session, sortir au frigo mardi soir/)
  const fresh = menu({ plats: [plat({ jours: [3] })], preparations: [{ ...roast({ a: 1 }), frigo_jours: 2, congelable: false }] })
  assert.equal(errs(fresh, "[conservation]").length, 1)
})

test("check returns a structured report the app can render", () => {
  const r = check(menu({ plats: [plat({ repas: ["soir"] })] }), data())
  // aubergine : besoin 400 g, achetée à la pièce de 300 g → 2 pièces à 3,5 €/kg
  assert.deepEqual(r.courses.find((c) => c.nom === "aubergine"), {
    rayon: "Fruits et légumes",
    nom: "aubergine",
    besoin: "400 g (~1 ¼ pièce)",
    achat: "600 g (~2 pièces)",
    surplus: true,
    cout: 2.1,
    verifier: [],
    recettes: [{ recette: "Dinde au riz", quantite: "400 g (~1 ¼ pièce)" }],
  })
  assert.deepEqual(r.planning, [{ jour: 1, repas: [{ moment: "soir", id: "a", plat: "Dinde au riz", parts: 2, mangeurs: [], congele: false }] }])
  assert.equal(Math.round(r.nutrition[0].portion.kcal), 450)
  assert.deepEqual(r.couts[0], { plat: "Dinde au riz", total: 6.04, portion: 3.02 })
  assert.equal(r.session_min, 60)
  assert.deepEqual(check({ ...menu(), plats: [] }, data()).courses, [])
})

test("messages name the real weekday of a plan that starts on Wednesday; an old menu without depart starts on Monday", () => {
  const tard = plat({ jours: [4], repas: ["midi"], parts: [2], mangeurs: [["a", "b"]], frigo_jours: 3 })
  const orzo = plat({ id: "o", nom: "Orzo", portions: 6, jours: [1, 4], repas: ["midi", "soir"], parts: [2, 4], congelable: true, frigo_jours: 2 })
  const sans = [{ jour: 1, moment: "soir" as const, mangeurs: ["x"] }]
  const d = data({ foyer: { ...foyer, personnes: [{ id: "x", nom: "Inès", regime: "omnivore", sans_porc: false, allergenes: [], exclus: [], a_eviter: [] }] } })
  const lire = (over: Partial<Menu>) => {
    const r = check(menu({ params: { portions: 8, plats: 2, budget: 100 }, plats: [tard, orzo], non_couverts: sans, ...over }), d)
    return [...r.errors.map(enClair).filter((e) => /^\[(conservation|repas)\]/.test(e)), ...r.warnings.map(enClair).filter((w) => w.startsWith("[repas]")), ...r.congelateur, r.out.match(/^PLANNING\n(.*)$/m)![1]]
  }
  assert.deepEqual(lire({ depart: 3, decalage: 0 }), [
    "[conservation] Dinde au riz : servi samedi mais ne tient que 3 j et ne se congèle pas",
    "[repas] mercredi soir : rien de prévu pour Inès",
    "Orzo : 4 portions pour samedi soir → sortir vendredi soir",
    "Mer : midi Orzo (frigo)",
  ])
  assert.deepEqual(lire({}), [
    "[conservation] Dinde au riz : servi jeudi mais ne tient que 3 j et ne se congèle pas",
    "[repas] lundi soir : rien de prévu pour Inès",
    "Orzo : 4 portions pour jeudi soir → sortir mercredi soir",
    "Lun : midi Orzo (frigo)",
  ])
})

// Catalogue, référentiel, foyer et menus de test partagés par les tests de bc/
import { readFileSync } from "node:fs"
import { check } from "./check.ts"
import { enClair } from "./problemes.ts"
import type { Catalog, Data, Foyer, Menu, Personne, Plat, Prep, Reference } from "./types.ts"

export const reel: Catalog = JSON.parse(readFileSync(new URL("../data/ingredients.json", import.meta.url), "utf8"))

export const catalog: Catalog = {
  "bœuf haché 15 %": { cat: "viande", unite: "g", prix: 13, vendu_par: 500, rayon: "Boucherie" },
  "filet de dinde": { cat: "viande", unite: "g", prix: 16, vendu_par: 500, rayon: "Boucherie", ciqual: "d" },
  oignon: { cat: "legume", unite: "g", prix: 2.5, poids_piece: 150, rayon: "Fruits et légumes" },
  aubergine: { cat: "legume", unite: "g", prix: 3.5, poids_piece: 300, rayon: "Fruits et légumes", ciqual: "a" },
  courgette: { cat: "legume", unite: "g", prix: 3, rayon: "Fruits et légumes" },
  "riz basmati": { cat: "feculent_sec", unite: "g", prix: 3, vendu_par: 1000, rayon: "Épicerie", ciqual: "r" },
  "riz rond": { cat: "feculent_sec", unite: "g", prix: 2, rayon: "Épicerie", placard: true },
  œuf: { cat: "oeuf", unite: "piece", prix: 0.35, vendu_par: 12, poids_piece: 55, rayon: "Crèmerie" },
  "pain burger": { cat: "pain", unite: "piece", prix: 0.5, vendu_par: 4, poids_piece: 75, rayon: "Boulangerie" },
  citron: { cat: "fruit", unite: "piece", prix: 0.6, rayon: "Fruits et légumes" },
  coriandre: { cat: "herbe", unite: "g", prix: 30, vendu_par: 30, rayon: "Fruits et légumes" },
  saumon: { cat: "poisson", unite: "g", prix: 25, vendu_par: 250, rayon: "Poissonnerie", allergenes: ["poissons"], animal: ["poisson"] },
  "huile d'olive": { cat: "matiere_grasse", unite: "ml", prix: 10, rayon: "Épicerie", placard: true, ciqual: "h" },
  cumin: { cat: "epice", unite: "g", prix: 40, rayon: "Épices", placard: true, g_par_cs: 6 },
}

export const reference: Reference = {
  groupes: {
    proteine: { min: 0.7, max: 1.6, ref: { viande: 130, poisson: 130, oeuf: 110 } },
    feculent: { min: 0.6, max: 1.6, ref: { feculent_sec: 80, pain: 80 } },
    legume: { min: 0.6, max: 2.5, ref: { legume: 200 } },
  },
  autres: ["fruit", "herbe", "matiere_grasse", "epice"],
  nutrition: { kcal_min: 400, kcal_max: 900, proteines_min: 20, lipides_max: 30, ags_max: 10, sel_max: 2.5, fibres_min: 5 },
  co2: { faible: 0.9, eleve: 2 },
  garde_achat: { "Fruits et légumes": 5, Boulangerie: 2, Boucherie: 2, Poissonnerie: 1, Crèmerie: 10, Frais: 7, Épicerie: 180, "Épicerie du monde": 180, Épices: 365, Surgelés: 90 },
}

export const foyer: Foyer = {
  budget_max: 100,
  session_max_min: 240,
  anti_repetition_semaines: 2,
  exclus: ["coriandre"],
  a_eviter: ["poisson"],
  cuisines: ["levantine", "indienne", "américaine", "coréenne"],
}

export const food = (kcal: number, proteines: number, glucides: number, lipides: number, fibres: number, sel: number) =>
  ({ nom: "x", groupe: "x", kcal, proteines, glucides, lipides, sucres: 0, fibres, ags: lipides / 2, sel })

export const ciqual = { d: food(100, 20, 0, 2, 0, 0.2), r: food(350, 7, 78, 1, 1, 0), a: food(20, 1, 3, 0.2, 3, 0), h: food(900, 0, 0, 100, 0, 0) }

export const data = (over: Partial<Data> = {}): Data => ({ catalog, reference, foyer, history: [], ciqual, ...over })

// 2 portions : 1,0 portion/pers de protéine, de féculent et de légume
export const plat = (over: Partial<Plat> = {}): Plat => ({
  id: "a",
  nom: "Dinde au riz",
  cuisine: "levantine",
  portions: 2,
  jours: [1],
  frigo_jours: 3,
  congelable: false,
  ingredients: [
    { nom: "filet de dinde", qte: 260, unite: "g" },
    { nom: "riz basmati", qte: 160, unite: "g" },
    { nom: "aubergine", qte: 400, unite: "g" },
  ],
  ...over,
})

export const menu = (over: Partial<Menu> = {}): Menu => ({
  semaine: "2026-W40",
  params: { portions: 2, plats: 1, budget: 100 },
  plats: [plat()],
  preparations: [],
  session: [{ texte: "Tout cuire", min: 60, pour: ["a"] }],
  ...over,
})

export const roast = (repartition: Record<string, number>): Prep => ({
  id: "roti",
  nom: "Légumes rôtis",
  frigo_jours: 3,
  congelable: true,
  ingredients: [{ nom: "aubergine", qte: 1000, unite: "g" }],
  repartition,
})

export const errs = (m: Menu, tag: string, d = data()) => check(m, d).errors.map(enClair).filter((e) => e.startsWith(tag))

export const warns = (m: Menu, tag: string, d = data()) => check(m, d).warnings.map(enClair).filter((w) => w.startsWith(tag))

export const personne = (nom: string, over: Partial<Personne> = {}): Personne => ({ nom, regime: "omnivore", sans_porc: false, allergenes: [], exclus: [], a_eviter: [], ...over })

// le vrai catalogue, annoté ; chacun mange chaque plat
export const avec = (...personnes: Personne[]) => data({ catalog: reel, foyer: { ...foyer, exclus: [], a_eviter: [], personnes } })

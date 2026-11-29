import { readFileSync, writeFileSync } from "node:fs"
import type { Catalog } from "../bc/types.ts"

// Données ouvertes de l'ADEME : l'empreinte carbone d'Agribalyse 4 par code CIQUAL (data/co2.json, kg CO2e par kg)
// et le calendrier national des fruits et légumes de saison d'Impact CO2 (champ saison des articles frais du catalogue).
const AGRIBALYSE = "https://data.ademe.fr/data-fair/api/v1/datasets/shxqzuee9i461wn9lmdsbnvr/lines?size=10000&select=Code_CIQUAL,Changement_climatique"
const SAISON = (mois: number) => `https://impactco2.fr/api/v1/fruitsetlegumes?month=${mois}`

// produit du calendrier → articles frais du catalogue ; ceux qui n'y sont pas (herbes, pomme de terre, gingembre…) n'ont pas de saison
const PRODUITS: Record<string, string[]> = {
  abricot: ["abricot"],
  ail: ["ail"],
  ananas: ["ananas"],
  artichaut: ["artichaut"],
  asperge: ["asperge blanche", "asperge verte"],
  aubergine: ["aubergine"],
  avocat: ["avocat"],
  banane: ["banane"],
  blette: ["blette"],
  brocoli: ["brocoli"],
  carotte: ["carotte"],
  celeri: ["céleri branche", "céleri-rave"],
  cerise: ["cerise"],
  chou: ["chou blanc", "chou rouge", "chou vert", "chou kale"],
  choudebruxelles: ["chou de Bruxelles"],
  choufleur: ["chou-fleur"],
  citron: ["citron"],
  clementine: ["clémentine"],
  coing: ["coing"],
  concombre: ["concombre"],
  courge: ["courge butternut", "courge spaghetti", "potimarron"],
  courgette: ["courgette"],
  cresson: ["cresson"],
  echalote: ["échalote"],
  endive: ["endive"],
  epinard: ["épinards frais"],
  fenouil: ["fenouil"],
  figue: ["figue"],
  fraise: ["fraise"],
  framboise: ["framboise"],
  grenade: ["grenade"],
  haricotvert: ["haricot vert"],
  kiwi: ["kiwi"],
  laitue: ["laitue", "batavia", "romaine", "sucrine", "frisée", "mesclun"],
  mache: ["mâche"],
  mais: ["épi de maïs"],
  mangue: ["mangue"],
  melon: ["melon"],
  mure: ["mûre"],
  myrtille: ["myrtille"],
  navet: ["navet"],
  nectarine: ["nectarine"],
  oignon: ["oignon jaune", "oignon rouge", "oignon nouveau"],
  orange: ["orange"],
  pamplemousse: ["pamplemousse"],
  panais: ["panais"],
  peche: ["pêche"],
  petitpois: ["petits pois frais", "pois gourmand"],
  poire: ["poire"],
  poireau: ["poireau"],
  poivron: ["poivron jaune", "poivron rouge", "poivron vert"],
  pomme: ["pomme à croquer", "pomme à cuire"],
  potiron: ["potiron"],
  prune: ["prune"],
  radis: ["radis"],
  raisin: ["raisin"],
  rhubarbe: ["rhubarbe"],
  tomate: ["tomate", "tomate cerise"],
  topinambour: ["topinambour"],
}

const json = async <T>(url: string): Promise<T> => {
  const r = await fetch(url)
  if (!r.ok) throw new Error(`${url} : ${r.status}`)
  return (await r.json()) as T
}

if (import.meta.main) {
  const lignes = (await json<{ results: { Code_CIQUAL: string; Changement_climatique: number }[] }>(AGRIBALYSE)).results
  const co2 = Object.fromEntries(lignes.toSorted((a, b) => a.Code_CIQUAL.localeCompare(b.Code_CIQUAL)).map((l) => [l.Code_CIQUAL, Math.round(l.Changement_climatique * 1000) / 1000]))
  writeFileSync(new URL("../data/co2.json", import.meta.url), JSON.stringify(co2, null, 1) + "\n")

  const mois = new Map<string, number[]>()
  for (let m = 1; m <= 12; m++)
    for (const p of (await json<{ data: { slug: string }[] }>(SAISON(m))).data) mois.set(p.slug, [...(mois.get(p.slug) ?? []), m])
  const chemin = new URL("../data/ingredients.json", import.meta.url)
  const catalog: Catalog = JSON.parse(readFileSync(chemin, "utf8"))
  for (const [slug, noms] of Object.entries(PRODUITS))
    for (const nom of noms) {
      if (!catalog[nom]) throw new Error(`${nom} absent du catalogue`)
      if (!mois.has(slug)) throw new Error(`${slug} absent du calendrier`)
      catalog[nom].saison = mois.get(slug)
    }
  writeFileSync(chemin, JSON.stringify(catalog, null, 2) + "\n")
  console.log(`${Object.keys(co2).length} codes → data/co2.json, ${Object.values(PRODUITS).flat().length} articles de saison`)
}

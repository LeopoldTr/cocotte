import { annulations } from "./allergenes-annule.ts"
import { allergenesDesTextes } from "./allergenes-texte.ts"
import type { RecetteLue } from "./allergenes-texte.ts"
import { lookup } from "./catalogue.ts"
import { norm } from "./commun.ts"
import { lieux, phrasesAlertes as phrases, motifs, sansParentheses } from "./messages/regimes.ts"
import { enFrancais } from "./messages.ts"
import type { Langue, Texte } from "./messages.ts"
import { ALLERGENES, ANIMAUX } from "./types.ts"
import type { Allergene, Catalog, Item, Line, Personne, Regime } from "./types.ts"

// singulier approché : s ou x final retiré des mots de plus de 3 lettres
// mémoïsé : appelé sur les mêmes noms du catalogue pour chaque terme et chaque recette
const motsDe = new Map<string, string[]>()
const mots = (s: string) => {
  let m = motsDe.get(s)
  if (!m) motsDe.set(s, (m = norm(s).split(" ").filter(Boolean).map((w) => (w.length > 3 ? w.replace(/[sx]$/, "") : w))))
  return m
}
const VOLAILLES = ["poulet", "dinde", "canard", "pintade", "caille", "chapon", "coquelet", "poule", "volaille", "oie"]
// le porc compte comme viande, même dans une fiche apprise qui l'oublie
const animaux = (it: Item): string[] => (it.animal?.includes("porc") ? [...it.animal, "viande"] : (it.animal ?? []))
export const animal = (...xs: string[]) => (it: Item) => animaux(it).some((a) => xs.includes(a))
const allergene = (...xs: string[]) => (it: Item) => !!it.allergenes?.some((a) => xs.includes(a))
const pique = (it: Item) => it.piquant === true
// Libellés (après norm() et singulier) qui lisent les annotations du catalogue plutôt que les noms
const LIBELLES: Record<string, (it: Item, noms: string[][]) => boolean> = {
  viande: animal("viande"),
  "viande rouge": (it, noms) => animal("viande")(it) && !noms.some((n) => n.some((w) => VOLAILLES.includes(w))),
  porc: animal("porc"),
  poisson: animal("poisson"),
  "fruit de mer": allergene("crustaces", "mollusques"),
  "produit laitier": animal("lait"),
  laitage: animal("lait"),
  lactose: animal("lait"),
  oeuf: animal("oeuf"),
  gluten: allergene("gluten"),
  piquant: pique,
  epice: pique,
  pimente: pique,
  fort: pique,
  // catégories d'allergènes et régimes écrits en « ne mange pas » avant les profils
  arachide: allergene("arachides"),
  "fruit a coque": allergene("fruits_a_coque"),
  pescetarien: animal("viande"),
  vegetarien: animal("viande", "poisson"),
  vegetalien: animal(...ANIMAUX),
  vegan: animal(...ANIMAUX),
}

// Un terme libre (« ne mange pas », « préfère éviter ») attrape un article par un libellé connu, sinon par ses mots entiers dans le nom ou un alias (« vin » attrape donc le vinaigre de vin), jamais par la catégorie.
export function correspond(terme: string, nom: string, it: Item): boolean {
  const t = mots(terme)
  const noms = [nom, ...(it.alias ?? [])].map(mots)
  const cle = t.join(" ")
  if (Object.hasOwn(LIBELLES, cle)) return LIBELLES[cle](it, noms)
  return t.length > 0 && noms.some((n) => n.some((_, i) => t.every((w, j) => n[i + j] === w)))
}

export const correspondances = (terme: string, cat: Catalog): string[] =>
  Object.keys(cat)
    .filter((nom) => correspond(terme, nom, cat[nom]))
    .sort((a, b) => a.localeCompare(b, "fr"))

export const ALLERGENE_NOM: Record<Allergene, string> = {
  gluten: "gluten",
  crustaces: "crustacés",
  oeufs: "œufs",
  poissons: "poissons",
  arachides: "arachides",
  soja: "soja",
  lait: "lait",
  fruits_a_coque: "fruits à coque",
  celeri: "céleri",
  moutarde: "moutarde",
  sesame: "sésame",
  sulfites: "sulfites",
  lupin: "lupin",
  mollusques: "mollusques",
}
// origines interdites et nom du régime, au masculin comme dans le profil
const REGIMES: Record<Regime, { interdits: string[]; nom: string }> = {
  omnivore: { interdits: [], nom: "omnivore" },
  pescetarien: { interdits: ["viande"], nom: "pescétarien" },
  vegetarien: { interdits: ["viande", "poisson"], nom: "végétarien" },
  vegetalien: { interdits: [...ANIMAUX], nom: "vegan" },
}

// Ce que le foyer vérifie sur une étiquette : ses allergies, et les origines que ses régimes interdisent
export const aVerifier = (personnes: Personne[]) => ({
  allergies: ALLERGENES.filter((a) => personnes.some((p) => p.allergenes.includes(a))),
  origines: [...new Set(personnes.flatMap((p) => [...REGIMES[p.regime].interdits, ...(p.sans_porc ? ["porc"] : [])]))],
})

export type Ecart = { type: "allergene" | "exclu" | "a_eviter" | "etiquette"; article: string; qui: string; motif: Texte; mention?: Texte; annule?: Texte[] }
// Ce que des ingrédients posent comme problème aux mangeurs, article par article : assez pour un régime ou un « ne mange pas », pas pour une allergie (ecartsRecette).
export function ecarts(lignes: Line[], personnes: Personne[], cat: Catalog): Ecart[] {
  const e: Ecart[] = []
  const { allergies, origines } = aVerifier(personnes)
  for (const l of lignes) {
    const found = lookup(cat, l.nom)
    if (!found) continue
    const [article, it] = found
    const add = (type: Ecart["type"], qui: string, motif: Texte) => e.push({ type, article, qui, motif })
    for (const p of personnes) {
      for (const a of it.allergenes ?? []) if (p.allergenes.includes(a)) add("allergene", p.nom, motifs.allergene(a, ALLERGENE_NOM[a]))
      if (animal(...REGIMES[p.regime].interdits)(it)) add("exclu", p.nom, motifs.regime(p.regime, REGIMES[p.regime].nom))
      else if (p.sans_porc && animal("porc")(it)) add("exclu", p.nom, motifs.sansPorc())
      for (const t of p.exclus) if (correspond(t, article, it)) add("exclu", p.nom, motifs.neMangePas(t))
      for (const t of p.a_eviter) if (correspond(t, article, it)) add("a_eviter", p.nom, motifs.prefereEviter(t))
    }
    if (it.appris && !it.allergenes && allergies.length) add("etiquette", "", motifs.allergenesInconnus())
    if (it.appris && !it.animal && origines.length) add("etiquette", "", motifs.origineInconnue())
  }
  return e
}

// Les écarts d'une recette entière : ses ingrédients, et les allergènes que ses textes nomment sans qu'ils y figurent (mention : le mot et où ; annule : les phrases qui empêchent de croire son « sans … »).
// Une allergie se lit toujours ici ; elle vaut pour toute la session, cuisinée en commun.
export function ecartsRecette(r: RecetteLue, personnes: Personne[], cat: Catalog): Ecart[] {
  const e = ecarts(r.ingredients, personnes, cat)
  const allergiques = personnes.filter((p) => p.allergenes.length)
  if (!allergiques.length) return e
  const deja = new Set(allergenesDesIngredients(r.ingredients, cat))
  const concernes = (a: Allergene) => allergiques.filter((p) => p.allergenes.includes(a))
  for (const x of allergenesDesTextes(r, cat).filter((x) => !deja.has(x.allergene) && concernes(x.allergene).length)) {
    const annule = annulations(r, x, cat).map(({ phrase, ou }) => lieux.mot(phrase, [ou]))
    for (const p of concernes(x.allergene)) e.push({ type: "allergene", article: x.mot, qui: p.nom, motif: motifs.allergene(x.allergene, ALLERGENE_NOM[x.allergene]), mention: lieux.mot(x.mot, x.ou), annule })
  }
  return e
}
const allergenesDesIngredients = (lignes: Line[], cat: Catalog) => lignes.flatMap((l) => lookup(cat, l.nom)?.[1].allergenes ?? [])

const RANG: Record<Ecart["type"], number> = { allergene: 0, exclu: 1, a_eviter: 2, etiquette: 3 }

const uniques = (textes: Texte[]) => [...new Map(textes.map((x) => [x.fr, x])).values()]
const citer = (xs: Ecart[], langue: Langue) => {
  const annule = uniques(xs.flatMap((x) => x.annule ?? []))
  return [...new Set(xs.map((x) => x.mention?.[langue] ?? x.article)), ...(annule.length ? [phrases.sansNonCru(annule)[langue]] : [])].join(", ")
}

// Les écarts d'une recette en phrases, par personne et par motif, les plus graves d'abord ; qui ne peut pas la manger aura un autre plat
export const alertesT = (r: RecetteLue, personnes: Personne[], cat: Catalog): Texte[] => enPhrases(ecartsRecette(r, personnes, cat))

// Ce que quelqu'un préfère éviter dans une recette, à dire avant de la choisir ; les allergies ont leur propre mention
export const aEviterT = (r: Pick<RecetteLue, "ingredients">, personnes: Personne[], cat: Catalog): Texte[] => enPhrases(ecarts(r.ingredients, personnes, cat).filter((x) => x.type === "a_eviter"))

function enPhrases(liste: Ecart[]): Texte[] {
  return [...Map.groupBy(liste, (x) => `${x.type}|${x.qui}|${x.type === "exclu" ? "" : x.motif.fr}`).values()]
    .sort((a, b) => RANG[a[0].type] - RANG[b[0].type])
    .map((xs) => {
      const { type, qui, motif } = xs[0]
      const articles = [...new Set(xs.map((x) => x.article))].join(", ")
      if (type === "allergene") return phrases.allergie(qui, motif, { fr: citer(xs, "fr"), en: citer(xs, "en") })
      if (type === "exclu") return phrases.neLaMangeraPas(qui, [...new Map(xs.map((x) => sansParentheses(x.motif)).map((x) => [x.fr, x])).values()])
      if (type === "etiquette") return phrases.etiquette(motif, articles)
      return phrases.aEviter(qui, motif, articles)
    })
}

export const alertes = (r: RecetteLue, personnes: Personne[], cat: Catalog): string[] => enFrancais(alertesT(r, personnes, cat))

// Ce que les cartes et la fiche disent d'une recette ; un article à l'origine inconnue ne laisse promettre aucun régime
export function etiquettes(r: RecetteLue, cat: Catalog) {
  const lignes = r.ingredients
  const presents = new Set([...allergenesDesIngredients(lignes, cat), ...allergenesDesTextes(r, cat).map((x) => x.allergene)])
  const items = lignes.flatMap((l) => lookup(cat, l.nom)?.[1] ?? [])
  const sans = (...interdits: string[]) => items.every((it) => !(it.appris && !it.animal) && !animal(...interdits)(it))
  return {
    vegetarien: sans("viande", "poisson"),
    vegetalien: sans(...ANIMAUX),
    sans_porc: sans("porc"),
    allergenes: ALLERGENES.filter((a) => presents.has(a)),
    piquant: items.some(pique),
    // fiches apprises sans allergènes : « aucun allergène » serait une promesse qu'on ne peut pas tenir
    inconnus: lignes.flatMap((l) => {
      const found = lookup(cat, l.nom)
      return found?.[1].appris && !found[1].allergenes ? [found[0]] : []
    }),
  }
}

// Quelqu'un du foyer est allergique : l'app et l'assistant rappellent alors que le contrôle ne voit pas tout
export const allergique = (personnes: Pick<Personne, "allergenes">[]) => personnes.some((p) => p.allergenes.length > 0)

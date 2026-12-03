import { lookup } from "./catalogue.ts"
import { norm } from "./commun.ts"
import { marquerIngredients } from "./etapes.ts"
import type { Catalog, Menu, Plat, Prep, Reference } from "./types.ts"

// tous les s et x finaux retirés : un mot et ses pluriels (« gras », « grass ») ont la même racine
const racine = (w: string) => w.replace(/[sx]+$/, "")
const accents = (s: string) => s.toLowerCase().normalize("NFC").replace(/œ/g, "oe").replace(/æ/g, "ae").replace(/[‘’]/g, "'")
type NomCatalogue = { raw: string; key: string; n: string; racines: string[]; re: RegExp }
// un mot accentué doit l'être dans le texte : « mais » n'est pas du maïs
const malAccentue = (texte: string, x: NomCatalogue) => !x.n.includes(" ") && /[^\x00-\x7f]/.test(accents(x.raw)) && !accents(texte).includes(accents(x.raw))

// Les articles qu'une étape nomme, les noms les plus longs d'abord : « oignon rouge » ne doit pas aussi compter comme « oignon »
function mentionnes(texte: string, normalise: string, names: NomCatalogue[]): NomCatalogue[] {
  let text = normalise
  // tri rapide : un nom dont un mot manque au texte ne peut pas y figurer
  const presents = new Set(text.split(" ").map(racine))
  const trouves: NomCatalogue[] = []
  for (const x of names.filter((x) => x.racines.every((w) => presents.has(w)))) {
    x.re.lastIndex = 0
    if (!x.re.test(text) || malAccentue(texte, x)) continue
    text = text.replace(x.re, "#")
    trouves.push(x)
  }
  return trouves
}

// un article nommé par une étape : sa clé, son nom tel qu'écrit, et l'ingrédient des recettes de l'étape qu'il désigne (aucun : un intrus)
export type Mention = { key: string; raw: string; sorti: string | null; libre: boolean }

// « à gros bouillons » décrit l'ébullition, pas du bouillon ; le nom d'une recette (« le poulet aux abricots ») n'est pas un ingrédient
// « le moule de 26 cm » est un ustensile : les moules à cuisiner se nomment au pluriel dans une étape
const ustensiles = (t: string) => t.replace(/ (?:gros|petits) bouillons? /g, " # ").replace(/ moule /g, " # ")
const exclusDe = (m: Menu) => ["gros bouillon", "petit bouillon", ...m.plats.map((p) => p.nom)]

export function mentionsSession(m: Menu, catalog: Catalog, reference: Reference): Mention[][] {
  const byId = new Map<string, Plat | Prep>([...m.plats, ...(m.preparations ?? [])].map((r) => [r.id, r]))
  const names = Object.entries(catalog)
    .flatMap(([key, it]) => [key, ...(it.alias ?? [])].map((raw) => ({ raw, key })))
    .map((x) => ({ ...x, n: norm(x.raw) }))
    .sort((a, b) => b.n.length - a.n.length)
    .map((x) => ({ ...x, racines: x.n.split(" ").map(racine), re: new RegExp(`(?<= )${x.n.split(" ").map((w) => `${w}(?:s|x)?`).join(" ")}(?= )`, "g") }))
  const libres = new Set((reference.libres ?? []).map((n) => lookup(catalog, n)?.[0]))
  const noms = m.plats.map((p) => norm(p.nom)).sort((a, b) => b.length - a.length)
  return (m.session ?? []).map((st) => {
    const used = new Set(st.pour.flatMap((id) => (byId.get(id)?.ingredients ?? []).flatMap((l) => lookup(catalog, l.nom)?.[0] ?? [])))
    const text = noms.reduce((t, nom) => t.replaceAll(` ${nom} `, " # "), ustensiles(` ${norm(st.texte)} `))
    return mentionnes(st.texte, text, names).map(({ key, raw, n }) => {
      // « le riz » d'une étape au riz basmati désigne le riz basmati, pas celui d'un vinaigre de riz ; « les abricots », l'abricot sec
      const generique = new RegExp(`^${n.split(" ").map((w) => `${w.replace(/(?<=..)[sx]$/, "")}(?:s|x)?`).join(" ")}(?: |$)`)
      const sorti = used.has(key) ? key : ([...used].find((u) => generique.test(norm(u))) ?? null)
      return { key, raw, sorti, libre: libres.has(sorti ?? key) }
    })
  })
}

// ce qu'une étape sort du placard, pour l'illustrer en cuisine : les ingrédients de sa recette qu'elle nomme, sans sel, poivre ni eau
export const ingredientsEtapes = (mentions: Mention[][]): string[][] =>
  mentions.map((ms) => [...new Set(ms.flatMap((x) => (x.sorti && !x.libre ? [x.sorti] : [])))])

// Relu à chaque lecture, sans rien réécrire : une session déjà planifiée (gestes d'avant) gagne ses ingrédients marqués.
export function annoterSession(m: Menu, catalog: Catalog, reference: Reference): Menu {
  if (!m.session?.length) return m
  const mentions = mentionsSession(m, catalog, reference)
  const exclus = exclusDe(m)
  return {
    ...m,
    session: m.session.map((st, i) =>
      st.gestes ? { ...st, gestes: marquerIngredients(st.gestes, mentions[i].flatMap((x) => (x.sorti && !x.libre ? [{ cle: x.sorti, nom: x.raw }] : [])), exclus) } : st,
    ),
  }
}

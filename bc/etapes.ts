import { norm } from "./commun.ts"

// Une étape lue une fois, à l'écriture : ses gestes, ses quantités en jetons (le texte autour se traduit seul) et ses minuteurs.

// une dose suit les portions ; une mesure (°C, %, min, L de contenant) reste telle qu'écrite
export type Dose = { qte: number; unite: "kg" | "g" | "ml" | "cl" | "cs" | "cc" }
export type Mesure = { valeur: number; unite: "°C" | "%" | "min" | "L" }
// un nom d'ingrédient du texte, marqué à la lecture pour être illustré : ingredient est sa clé dans le catalogue
export type Ingredient = { texte: string; ingredient: string }
export type Segment = { texte: string } | Ingredient | Dose | Mesure
export type DureeMinuteur = { min: number }
export type Structuree = { gestes: Segment[][]; minuteurs: DureeMinuteur[] }

// Après un point suivi d'une majuscule, ou sur « ; ». Jamais sur la virgule (« 1,2 kg »).
const COUPE = /(?<=\.)\s+(?=[A-ZÀ-Ý])|\s*;\s*/u
const QUANTITE = /((?:\d{1,3}(?:[   ]\d{3})+|\d+)(?:[,.]\d+)?)\s?(kg|g|ml|cl|L|cs|cc|c\. à soupe|c\. à café|°C|%|minutes?|min)(?!\p{L})/gu
const UNITE: Record<string, Dose["unite"] | Mesure["unite"]> = {
  ...Object.fromEntries(["kg", "g", "ml", "cl", "cs", "cc", "°C", "%", "min", "L"].map((u) => [u, u])),
  "c. à soupe": "cs",
  "c. à café": "cc",
  minute: "min",
  minutes: "min",
}
const MESURES = new Set(["°C", "%", "min", "L"])

const ENTIERE = new RegExp(`^${QUANTITE.source}$`, "u")

function jeton(morceau: string): Segment {
  const m = ENTIERE.exec(morceau)
  if (!m) return { texte: morceau }
  const n = Number(m[1].replace(/\s/gu, "").replace(",", "."))
  const unite = UNITE[m[2]]
  return MESURES.has(unite) ? ({ valeur: n, unite } as Mesure) : ({ qte: n, unite } as Dose)
}

export const segments = (geste: string): Segment[] =>
  geste
    .replace(QUANTITE, "\0$&\0")
    .split("\0")
    .filter(Boolean)
    .map(jeton)

// les durées écrites, sans doublon, sinon le temps sans surveillance (« Cuire jusqu'à ce que ce soit tendre » mijote 30 min)
function minuteurs(gestes: Segment[][], attente: number): DureeMinuteur[] {
  const ecrites = gestes.flat().flatMap((s) => ("valeur" in s && s.unite === "min" ? [{ min: Math.round(s.valeur) }] : []))
  const uniques = ecrites.filter((m, j) => m.min > 0 && ecrites.findIndex((x) => x.min === m.min) === j)
  return uniques.length || Math.round(attente) <= 0 ? uniques : [{ min: Math.round(attente) }]
}

export function structurer(texte: string, attente = 0): Structuree {
  const gestes = texte
    .split(COUPE)
    .filter((g) => g.trim())
    .map(segments)
  return { gestes, minuteurs: minuteurs(gestes, attente) }
}

export const structurerEtape = <E extends { texte: string; attente?: number }>(e: E): E & Structuree => ({ ...e, ...structurer(e.texte, e.attente) })

// nom : tel qu'écrit dans le catalogue (« yaourt grec 0 % », « maïs ») ; cle : l'article des recettes qu'il désigne
export type Forme = { cle: string; nom: string }

const MOT = /[\p{L}\p{N}]+/gu
const ACCOLES = /^[\s'’-]+$/u
const accents = (s: string) => s.toLowerCase().normalize("NFC").replace(/œ/g, "oe").replace(/æ/g, "ae")
type Mot = { brut: string; n: string; debut: number; fin: number }
type Motif = { cle: string; mots: string[]; accentue: string | null }

// « yaourt grec 0 » : le « 0 % » est déjà une mesure, seul « yaourt grec » est dans le texte
function motif(f: Forme): Motif {
  const n = norm(f.nom)
  // un mot accentué doit l'être dans le texte : « mais » n'est pas du maïs
  const accentue = !n.includes(" ") && /[^ -~]/.test(f.nom) ? accents(f.nom) : null
  return { cle: f.cle, mots: n.replace(/(?:^| )\d.*$/, "").split(" "), accentue }
}

const pluriel = (mot: string, w: string) => mot === w || mot === `${w}s` || mot === `${w}x`
const accorde = (m: Motif, mot: Mot) => !m.accentue || pluriel(accents(mot.brut), m.accentue)
const colle = (texte: string, suite: Mot[], j: number) => j === 0 || ACCOLES.test(texte.slice(suite[j - 1].fin, suite[j].debut))

// le nombre de mots du motif qui commence au mot i, 0 s'il n'y commence pas
function trouve(texte: string, mots: Mot[], i: number, m: Motif): number {
  const suite = mots.slice(i, i + m.mots.length)
  const ok = suite.length === m.mots.length && m.mots.every((w, j) => pluriel(suite[j].n, w) && colle(texte, suite, j))
  return ok && accorde(m, suite[0]) ? m.mots.length : 0
}

type Lecture = { texte: string; mots: Mot[]; motifs: Motif[]; bloques: Motif[]; vus: Set<string> }

// au mot i : combien de mots passer, et l'ingrédient qui y commence
function lire(l: Lecture, i: number): { saut: number; m?: Motif } {
  const bloque = l.bloques.find((b) => trouve(l.texte, l.mots, i, b) > 0)
  if (bloque) return { saut: bloque.mots.length }
  const m = l.motifs.find((x) => !l.vus.has(x.cle) && trouve(l.texte, l.mots, i, x) > 0)
  return m ? { saut: m.mots.length, m } : { saut: 1 }
}

function marquer(texte: string, motifs: Motif[], bloques: Motif[], vus: Set<string>): ({ texte: string } | Ingredient)[] {
  const mots = [...texte.matchAll(MOT)].map((x) => ({ brut: x[0], n: norm(x[0]), debut: x.index, fin: x.index + x[0].length }))
  const l = { texte, mots, motifs, bloques, vus }
  const sortie: { texte: string; ingredient?: string }[] = []
  let curseur = 0
  for (let i = 0; i < mots.length; ) {
    const { saut, m } = lire(l, i)
    if (m) {
      const fin = mots[i + saut - 1].fin
      sortie.push({ texte: texte.slice(curseur, mots[i].debut) }, { texte: texte.slice(mots[i].debut, fin), ingredient: m.cle })
      vus.add(m.cle)
      curseur = fin
    }
    i += saut
  }
  sortie.push({ texte: texte.slice(curseur) })
  return sortie.filter((s) => s.texte)
}

// Chaque ingrédient de l'étape marqué à sa première mention, les noms les plus longs d'abord ; jamais dans un autre mot ni dans un nom exclu (« gros bouillons », le nom d'une recette).
export function marquerIngredients(gestes: Segment[][], formes: Forme[], exclus: string[] = []): Segment[][] {
  const motifs = formes.map(motif).sort((a, b) => b.mots.length - a.mots.length)
  const bloques = exclus.map((nom) => motif({ cle: "", nom }))
  const vus = new Set<string>()
  return gestes.map((g) => g.flatMap((s): Segment[] => ("texte" in s && !("ingredient" in s) ? marquer(s.texte, motifs, bloques, vus) : [s])))
}

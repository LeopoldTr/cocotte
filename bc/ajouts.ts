import { norm } from "./commun.ts"
import type { Catalog } from "./types.ts"

// « pommes » et « pomme » se valent : on retire le s ou le x final de chaque mot
const racine = (mot: string) => (mot.length > 2 ? mot.replace(/[sx]$/, "") : mot)
const mots = (texte: string) => norm(texte).split(" ").filter(Boolean).map(racine)

const contient = (texte: string[], nom: string[]) => nom.length > 0 && texte.some((_, i) => nom.every((m, j) => texte[i + j] === m))

// Le rayon d'un article saisi à la main : celui du plus long nom ou alias du catalogue qu'il contient, null sinon ; une parenthèse (« (raclette) ») dit pour quoi, pas quoi
export function rayonAjout(nom: string, catalog: Catalog): string | null {
  const texte = mots(nom.replace(/\([^)]*\)/g, " "))
  const noms = Object.entries(catalog).flatMap(([cle, item]) => [cle, ...(item.alias ?? [])].map((n) => ({ rayon: item.rayon, mots: mots(n) })))
  const trouves = noms.filter((n) => contient(texte, n.mots))
  return trouves.reduce<(typeof trouves)[number] | null>((a, b) => (a && a.mots.join(" ").length >= b.mots.join(" ").length ? a : b), null)?.rayon ?? null
}

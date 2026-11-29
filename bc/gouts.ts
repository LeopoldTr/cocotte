// Le goût d'un foyer appris de ses avis (cœurs, passes, notes top et bof) sur les envies Jev des recettes, sans LLM.
// Seul l'ordre des envies est calibré : le goût est un écart de rangs (0 à 1) entre ce que le foyer aime et ce qu'il rejette.

export type Signal = { id: string; poids: 1 | -1 }
export type Rangs = Record<string, Record<string, number>>

// boîte, été et recevoir disent un contexte, pas un goût ; enfants est trop peu fiable (AUC 0,74) pour être appris
const CONTEXTE = new Set(["boite", "estival", "festif", "enfants"])
// sous une dizaine d'avis, le goût reste proche de neutre
const PRUDENCE = 8

const moyenne = (xs: number[]) => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : 0.5)

// pour chaque envie de goût : rang moyen des recettes aimées moins celui des rejetées, ramené vers 0 tant que les avis sont peu nombreux
export function gout(signaux: Signal[], rangs: Rangs): Record<string, number> {
  const notes = signaux.filter((s) => rangs[s.id])
  const envies = [...new Set(notes.flatMap((s) => Object.keys(rangs[s.id])))].filter((e) => !CONTEXTE.has(e))
  const prudence = notes.length / (notes.length + PRUDENCE)
  const de = (poids: number, e: string) => notes.filter((s) => s.poids === poids).map((s) => rangs[s.id][e])
  return Object.fromEntries(envies.map((e) => [e, Math.round((moyenne(de(1, e)) - moyenne(de(-1, e))) * prudence * 1000) / 1000]))
}

// ce qu'une recette a pour plaire à ce goût : ses rangs au-dessus ou en dessous du milieu, pondérés par le goût ; 0 sans note
export const affinite = (g: Record<string, number>, r: Record<string, number> | undefined) => (r ? Object.entries(g).reduce((s, [e, w]) => s + w * ((r[e] ?? 0.5) - 0.5), 0) : 0)

// Le paquet de Découvrir : l'ordre reçu (déjà mélangé) retrié par affinité au sein de chaque groupe de priorité,
// sauf une carte sur cinq qui reste tirée au hasard pour que le foyer découvre aussi ce qu'il n'aime pas encore.
export function ordonner<T>(xs: T[], groupe: (x: T) => number, score: (x: T) => number, explorer = 5): T[] {
  const parGout = [...xs].sort((a, b) => groupe(a) - groupe(b) || score(b) - score(a))
  const pris = new Set<T>()
  const hasard = [...xs].sort((a, b) => groupe(a) - groupe(b))
  return xs.map((_, i) => {
    const source = (i + 1) % explorer === 0 ? hasard : parGout
    const x = source.find((y) => !pris.has(y)) as T
    pris.add(x)
    return x
  })
}

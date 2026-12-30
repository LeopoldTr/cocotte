import { effective, lookup, toUnit } from "./catalogue.ts"
import { dejaCuit } from "./cuits.ts"
import type { Catalog, Line, Menu } from "./types.ts"

// Ce que les plats déjà cuisinés ont pris dans les courses et que le plan ne dit plus : un plat parti, réduit, ou dont la recette a changé.
// La liste le compte en plus de ce qu'il faut encore (bc/courses.ts) : ce qui est déjà dans un plat ne nourrit pas le suivant.
// Un plat remis au plan retrouve ce qu'il avait pris ; cuisiné à nouveau, un autre soir, il en redemande.

type Quantites = Map<string, number>
type Consommes = NonNullable<Menu["consommes"]>

// par article du catalogue et dans son unité
export function parArticle(lignes: Line[], cat: Catalog): Quantites {
  const q: Quantites = new Map()
  for (const { nom, n } of lignes.flatMap((l) => connue(l, cat))) q.set(nom, (q.get(nom) ?? 0) + n)
  return q
}
const connue = (l: Line, cat: Catalog) => {
  const found = lookup(cat, l.nom)
  return found ? [{ nom: found[0], n: toUnit(l, found[1]) ?? 0 }] : []
}

// ses repas mangés sous un autre nom (bc/modifier.ts) sont aussi les siens, sauf s'ils ont leur propre entrée
export const estDe = (id: string, consommes: Consommes) => (plat: string) => plat === id || (plat.startsWith(`${id}:`) && !(plat in consommes))

// le nom que prend un plat parti quand la même recette se cuisine à nouveau
export function nomLibre(m: Menu, id: string): string {
  let libre = `${id}:mange`
  while (libre in (m.consommes ?? {}) || m.plats.some((p) => p.id === libre)) libre += ":mange"
  return libre
}

// une coche retirée : le plat n'était pas cuisiné, il n'a rien pris
const jamaisCuits = (m: Menu, debut: number) => new Set(m.plats.filter((p) => !p.ajoute && !dejaCuit(m, p, debut)).map((p) => p.id))

// les recettes que le nouveau plan cuisine un soir à venir : ce qu'elles avaient pris avant n'y sert plus
function recuits(avant: Menu, apres: Menu, debut: number): Set<string> {
  const encore = (id: string) => avant.plats.some((p) => p.id === id && dejaCuit(avant, p, debut)) && !apres.plats.some((p) => p.id === nomLibre(avant, id))
  return new Set(apres.plats.filter((p) => p.jour_cuisson && !encore(p.id)).map((p) => p.id))
}

// ce que chaque plat déjà cuisiné a pris, lu dans l'ancien plan
function prisPar(avant: Menu, apres: Menu, debut: number, cat: Catalog): Map<string, Quantites> {
  const refaits = recuits(avant, apres, debut)
  const deja = avant.consommes ?? {}
  const nom = (id: string) => (refaits.has(id) ? nomLibre(avant, id) : id)
  const pris = new Map(Object.entries(deja).map(([id, xs]) => [nom(id), parArticle(xs, cat)]))
  // des repas mangés sous un autre nom sont déjà dans l'entrée de leur recette
  const compte = (id: string) => !(id in deja) && Object.keys(deja).some((x) => estDe(x, deja)(id))
  for (const p of avant.plats.filter((x) => dejaCuit(avant, x, debut) && !compte(x.id))) pris.set(nom(p.id), auPlus(pris.get(nom(p.id)), parArticle(effective(avant, p), cat)))
  return pris
}
// article par article, le plus que ce plat ait demandé
const auPlus = (a: Quantites = new Map(), b: Quantites): Quantites => new Map([...new Set([...a.keys(), ...b.keys()])].map((k) => [k, Math.max(a.get(k) ?? 0, b.get(k) ?? 0)]))

type Quand = { debut: number; catalogue: Catalog; achete: (article: string) => boolean }

// Le plan changé, avec ce que l'ancien avait déjà cuisiné ; achete : les articles cochés, les autres restent à acheter pour ce qu'il faut encore
export function consommer(avant: Menu | null, apres: Menu, { debut, catalogue, achete}: Quand): Menu {
  const { consommes: _, ...menu } = apres
  if (!avant) return menu
  const lignes = (q: Quantites): Line[] => [...q].filter(([nom]) => achete(nom)).map(([nom, qte]) => ({ nom, qte, unite: catalogue[nom].unite }))
  const pris: Consommes = Object.fromEntries([...prisPar(avant, apres, debut, catalogue)].map(([id, q]) => [id, lignes(q)]))
  const demande = (id: string) => parArticle(apres.plats.filter((p) => estDe(id, pris)(p.id)).flatMap((p) => effective(apres, p)), catalogue)
  const utile = (id: string, xs: Line[]) => xs.length > 0 && (id.includes(":") || xs.some((l) => l.qte > (demande(id).get(l.nom) ?? 0)))
  const gardes = Object.entries(pris).filter(([id, xs]) => utile(id, xs))
  return gardes.length ? { ...menu, consommes: Object.fromEntries(gardes) } : menu
}

// une coche retirée : ce que les plats qui ne sont plus cuisinés n'ont pas pris
export function relacher(m: Menu, debut: number): Consommes {
  const non = jamaisCuits(m, debut)
  return Object.fromEntries(Object.entries(m.consommes ?? {}).filter(([id]) => !non.has(id)))
}

// les articles pris par des plats déjà cuisinés et dont plus aucun plat à cuisiner n'a besoin : il n'y a plus rien à en racheter
export function plusACuisiner(m: Menu, debut: number, cat: Catalog): Set<string> {
  const encore = parArticle(m.plats.filter((p) => !dejaCuit(m, p, debut)).flatMap((p) => effective(m, p)), cat)
  return new Set(Object.values(m.consommes ?? {}).flatMap((xs) => xs.map((l) => l.nom)).filter((nom) => !encore.has(nom)))
}

// décoché, un article n'avait pas été acheté : aucun plat ne l'a donc pris
export const sansArticle = (consommes: Consommes, article: string): Consommes => Object.fromEntries(Object.entries(consommes).map(([id, xs]) => [id, xs.filter((l) => l.nom !== article)]))

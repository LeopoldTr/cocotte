import { effective, lookup } from "./catalogue.ts"
import { dejaCuit } from "./cuits.ts"
import type { Catalog, Line, Menu } from "./types.ts"

// Ce que les plats déjà cuisinés ont pris dans les courses et que le plan ne dit plus : un plat parti, réduit, ou dont la recette a changé.
// La liste le compte en plus de ce qu'il faut encore (bc/courses.ts) : ce qui est déjà dans un plat ne nourrit pas le suivant.

type Consommes = NonNullable<Menu["consommes"]>

const cle = (l: Line) => `${l.nom}\u0000${l.unite}`
const quantite = (xs: Line[], l: Line) => xs.filter((x) => cle(x) === cle(l)).reduce((n, x) => n + x.qte, 0)
const uniques = (xs: Line[]) => [...new Map(xs.map((l) => [cle(l), l])).values()]
// ligne par ligne, le plus que ce plat ait demandé
const auPlus = (a: Line[], b: Line[]) => uniques([...a, ...b]).map((l) => ({ ...l, qte: Math.max(quantite(a, l), quantite(b, l)) }))

// un plat parti sans avoir été mangé, puis remis, se cuisine à nouveau : ce qu'il avait pris reste sous un autre nom
function anciens(avant: Menu, apres: Menu): Consommes {
  const refait = (id: string) => !avant.plats.some((p) => p.id === id) && apres.plats.some((p) => p.id === id)
  const libre = (id: string): string => (avant.consommes?.[id] ? libre(`${id}:mange`) : id)
  return Object.fromEntries(Object.entries(avant.consommes ?? {}).map(([id, xs]) => [refait(id) ? libre(id) : id, xs]))
}

// ce que chaque plat déjà cuisiné a pris, lu dans l'ancien plan
function prisPar(avant: Menu, apres: Menu, debut: number): Consommes {
  const pris = anciens(avant, apres)
  const cuits = avant.plats.filter((p) => dejaCuit(avant, p, debut)).map((p) => [p.id, auPlus(pris[p.id] ?? [], effective(avant, p))])
  return { ...pris, ...Object.fromEntries(cuits) }
}

const demande = (m: Menu, id: string) => m.plats.filter((p) => p.id === id).flatMap((p) => effective(m, p))

// Le plan changé, avec ce que l'ancien avait déjà cuisiné ; debut : le créneau du prochain repas
export function consommer(avant: Menu | null, apres: Menu, debut: number): Menu {
  const { consommes: _, ...menu } = apres
  const pris = avant ? Object.entries(prisPar(avant, apres, debut)) : []
  const enPlus = pris.filter(([id, xs]) => xs.some((l) => l.qte > quantite(demande(apres, id), l)))
  return enPlus.length ? { ...menu, consommes: Object.fromEntries(enPlus) } : menu
}

// Seuls les articles gardés par ce filtre : ceux que le foyer a cochés, les autres restent à acheter pour ce qu'il faut encore
export function consommesDe(menu: Menu, catalogue: Catalog, garde: (article: string) => boolean): Menu {
  if (!menu.consommes) return menu
  const { consommes, ...reste } = menu
  const lignes = Object.entries(consommes).map(([id, xs]) => [id, xs.filter((l) => garde(lookup(catalogue, l.nom)?.[0] ?? l.nom))] as const).filter(([, xs]) => xs.length)
  return lignes.length ? { ...reste, consommes: Object.fromEntries(lignes) } : reste
}

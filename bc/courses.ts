import { effective, lookup, packOf, toUnit, unitPrice } from "./catalogue.ts"
import { EPS, round2, short } from "./commun.ts"
import type { Catalog, Foyer, Item, Line, Menu, Plat } from "./types.ts"

export type Row = { nom: string; item: Item; need: number; pack: number; packs: number; cost: number; reste: number; parts: Record<string, number>; deja: number }
export const EMBALLES = ["Épicerie", "Épicerie du monde", "Épices", "Boulangerie", "Frais", "Surgelés"]
// au marché, boucher et poissonnier servent le poids demandé : pas de barquette à arrondir
const A_LA_COUPE = ["Boucherie", "Poissonnerie"]
export const aLaCoupe = (f: Pick<Foyer, "lieu_courses">) => f.lieu_courses === "marche" || f.lieu_courses === "mixte"

const connues = (id: string, lignes: Line[], cat: Catalog) =>
  lignes.flatMap((l) => {
    const found = lookup(cat, l.nom)
    return found ? [{ id, nom: found[0], q: toUnit(l, found[1]) ?? 0 }] : []
  })
// ce que les plats déjà cuisinés ont pris d'un article encore demandé, au-delà de ce que le plan leur compte
function dejaPris(m: Menu, cat: Catalog, row: Row): number {
  const pris = Object.entries(m.consommes ?? {}).flatMap(([id, lignes]) => connues(id, lignes, cat)).filter((x) => x.nom === row.nom)
  const parPlat = Map.groupBy(pris, (x) => x.id)
  return [...parPlat].reduce((n, [id, xs]) => n + Math.max(0, xs.reduce((q, x) => q + x.q, 0) - (row.parts[id] ?? 0)), 0)
}

export function shopping(m: Menu, cat: Catalog, coupe = false): Row[] {
  const rows = new Map<string, Row>()
  for (const r of [...(m.preparations ?? []), ...m.plats]) {
    for (const l of r.ingredients) {
      const found = lookup(cat, l.nom)
      const q = found ? toUnit(l, found[1]) : null
      if (!found || q === null) continue
      const [nom, item] = found
      const row = rows.get(nom) ?? { nom, item, need: 0, pack: 0, packs: 0, cost: 0, reste: 0, parts: {}, deja: 0 }
      row.need += q
      row.parts[r.id] = (row.parts[r.id] ?? 0) + q
      rows.set(nom, row)
    }
  }
  for (const row of rows.values()) {
    row.deja = dejaPris(m, cat, row)
    row.need += row.deja
    const pack = coupe && A_LA_COUPE.includes(row.item.rayon) && row.item.unite !== "piece" ? 0 : packOf(row.item)
    row.pack = pack
    row.packs = pack ? Math.ceil(row.need / pack - EPS) : 0
    row.reste = pack ? row.packs * pack - row.need : 0
    row.cost = round2((pack ? row.packs * pack : row.need) * unitPrice(row.item))
  }
  return [...rows.values()]
}

const QUARTS = ["", "¼", "½", "¾"]
// au quart près (« 2 ¼ » plutôt que « 2,3 »), jamais zéro ; à l'unité à partir de 10
const quarts = (n: number) => {
  const q = n >= 10 ? Math.round(n) : Math.max(1, Math.round(n * 4)) / 4
  const e = Math.floor(q)
  return { q, texte: [e || "", QUARTS[(q - e) * 4]].filter(Boolean).join(" ") }
}
// le mot du conditionnement compte les pièces d'une conserve : « boîte de 400 g » → 2 boîtes
const pluriel = (n: number, mot: string) => (n >= 2 ? mot.replace(/^(\S+)/, "$1s") : mot)
const morceaux = (n: number, it: Item) => {
  const { q, texte } = quarts(n)
  return `${texte} ${pluriel(q, it.unite === "piece" && it.conditionnement ? it.conditionnement.split(" ")[0] : "pièce")}`
}
export const amount = (n: number, it: Item) => {
  const pp = it.poids_piece
  if (it.unite === "piece") return pp ? `${morceaux(n, it)} (~${short(n * pp)} g)` : morceaux(n, it)
  return pp && it.unite === "g" ? `${short(n)} g (~${morceaux(n / pp, it)})` : `${short(n)} ${it.unite}`
}
// épices et poudres du placard : l'équivalent en cuillères des recettes
export const cuilleres = (n: number, it: Item) => {
  if (it.unite !== "g" || !it.g_par_cs) return ""
  const cs = n / it.g_par_cs
  const demi = (x: number) => short(Math.max(0.5, Math.round(x * 2) / 2))
  return cs >= 1 ? ` (~${demi(cs)} cs)` : ` (~${demi(cs * 3)} cc)`
}
// ce qu'on achète : en conditionnements quand le catalogue le dit, sinon en paquets ou au poids
export const achatDe = (r: Row) => {
  const pack = r.pack
  if (pack && r.item.conditionnement) return `${r.packs} ${pluriel(r.packs, r.item.conditionnement)}`
  return !pack ? amount(r.need, r.item) : r.item.vendu_par ? `${r.packs} × ${amount(pack, r.item)}` : amount(r.packs * pack, r.item)
}
// un achat écrit par achatDe, relu : « 2 boîtes de 400 g » → 2 et « boîte de 400 g », sans l'équivalent en pièces
const lireAchat = (achat: string) => {
  const [, entier, quart, unite] = /^([\d,]*) ?([¼½¾]?) ?(.*)$/.exec(achat.replace(/ \(~.*\)$/, "")) as string[]
  return { n: Number(entier.replace(",", ".")) + QUARTS.indexOf(quart) / 4, unite: unite.replace(/^(\S+?)s(?= |$)/, "$1") }
}
// ce qu'on a déjà acheté couvre-t-il ce qu'il faut maintenant ? non si les deux ne se comparent pas
export const suffit = (achete: string, voulu: string) => {
  const [a, v] = [lireAchat(achete), lireAchat(voulu)]
  return a.unite === v.unite && a.n >= v.n
}
// un conseil court pour garder un reste
export const conseil = (it: Item) => {
  if (it.conditionnement) return `${it.conditionnement.split(" ")[0]} entamée : à transvaser, 3 jours au frigo`
  if (it.cat === "oeuf") return "œufs : au frigo, jusqu'à la date"
  if (it.cat === "herbe") return "dans un torchon humide au frigo, 3 jours"
  if (["Boucherie", "Poissonnerie"].includes(it.rayon)) return "à congeler le jour des courses"
  if (it.rayon === "Surgelés") return "au congélateur"
  if (["Crèmerie", "Frais"].includes(it.rayon)) return "au frigo, jusqu'à la date, 3 jours une fois ouvert"
  if (it.rayon === "Boulangerie") return "à congeler, se réchauffe au grille-pain"
  if (it.rayon === "Fruits et légumes") return "au frais, à finir dans la semaine"
  return "au placard, bien fermé"
}

// Coût de ce que le plat consomme réellement (parts de prépas incluses), hors placard.
export function dishCost(m: Menu, p: Plat, cat: Catalog): number {
  return effective(m, p).reduce((s, l) => {
    const found = lookup(cat, l.nom)
    const q = found && !found[1].placard ? toUnit(l, found[1]) : null
    return s + (q && found ? q * unitPrice(found[1]) : 0)
  }, 0)
}

import { lookup, toUnit } from "./catalogue.ts"
import { norm, pieces, short } from "./commun.ts"
import { erreur } from "./problemes.ts"
import { session as msg } from "./messages/schema.ts"
import type { Probleme } from "./problemes.ts"
import type { Catalog, Menu, Plat, Step, Usage } from "./types.ts"

const PARTAGES = new Set(["", "aucun", "plaque"])

// Simulation au plus tôt : un cuisinier est pris pendant `actif`, le résultat est prêt après `actif + attente`, un appareil sert une étape à la fois.
// Sans dépendances (session concaténée), chaque étape suit la précédente de sa recette.
// ponytail: glouton (départ au plus tôt, puis chemin le plus long), une estimation ; un vrai solveur si l'écart avec le réel compte
export function ordonnancer(steps: Step[], cuisiniers: number): { duree: number; debut: number[]; cuisinier: number[] } {
  const index = new Map(steps.map((st, i) => [st.id ?? `#${i}`, i]))
  const deps = steps.map((st, i) =>
    (st.apres ? st.apres.map((d) => index.get(d) ?? -1) : [steps.findLastIndex((x, j) => j < i && x.pour.join() === st.pour.join())]).filter((j) => j >= 0 && j < i),
  )
  const actif = (i: number) => steps[i].actif ?? steps[i].min
  const total = (i: number) => actif(i) + (steps[i].attente ?? 0)
  const prio = steps.map(() => 0)
  for (let i = steps.length - 1; i >= 0; i--) prio[i] = total(i) + Math.max(0, ...steps.map((_, j) => (deps[j].includes(i) ? prio[j] : 0)))
  const pret = steps.map(() => 0)
  const debut = steps.map(() => 0)
  const cuisinier = steps.map(() => 0)
  const libre = Array.from({ length: Math.max(1, cuisiniers) }, () => 0)
  const appareils = new Map<string, number>()
  const reste = new Set(steps.keys())
  while (reste.size) {
    let choix = -1
    let depart = Infinity
    for (const i of reste) {
      if (deps[i].some((d) => reste.has(d))) continue
      const poste = steps[i].poste ?? ""
      const t = Math.max(Math.min(...libre), ...deps[i].map((d) => pret[d]), PARTAGES.has(poste) ? 0 : (appareils.get(poste) ?? 0))
      if (t < depart || (t === depart && prio[i] > prio[choix])) [choix, depart] = [i, t]
    }
    const c = libre.indexOf(Math.min(...libre))
    debut[choix] = depart
    cuisinier[choix] = c
    libre[c] = depart + actif(choix)
    pret[choix] = depart + total(choix)
    if (!PARTAGES.has(steps[choix].poste ?? "")) appareils.set(steps[choix].poste ?? "", pret[choix])
    reste.delete(choix)
  }
  return { duree: Math.max(0, ...pret), debut, cuisinier }
}

// « 600 g d'aubergine » : une quantité, son unité, puis le nom d'un ingrédient (jusqu'à la ponctuation ou au nombre suivant)
const CITEE = /(\d{1,3}(?:[  ]\d{3})+|\d+)(?:[,.](\d+))?\s?(kg|g|ml|cl|l|cs|cc)\s+(?:de\s+|d['’]\s*)?([^,.;:()\d]+)/gi
const FACTEUR: Record<string, [string, number]> = { kg: ["g", 1000], l: ["ml", 1000], cl: ["ml", 10] }
const commence = (suite: string, nom: string) => new RegExp(`^ ${norm(nom).split(" ").map((w) => `${w}(?:s|x)?`).join(" ")}(?= )`).test(suite)
const proche = (a: number, b: number) => Math.abs(a - b) <= Math.max(1, b * 0.02)
type Citation = { cle: string; unite: string; valeur: number; texte: string; debut: number; fin: number }

// Les ingrédients crus d'une étape rattachés au catalogue, par clé ; les lignes fautives sont signalées dans `e`.
function parCleDe(st: Step, n: number, plats: Map<string, Plat>, cat: Catalog, e: Probleme[] = []): Map<string, Usage[]> {
  const parCle = new Map<string, Usage[]>()
  for (const u of st.utilise ?? []) {
    const p = plats.get(u.plat)
    const found = lookup(cat, u.nom)
    if (!p) {
      e.push(erreur("étape", msg.recetteInconnue(n, u.plat)))
      continue
    }
    if (!found || !p.ingredients.some((l) => lookup(cat, l.nom)?.[0] === found[0])) {
      e.push(erreur("équilibre", msg.pasIngredient(n, u.nom, p.nom)))
      continue
    }
    if (toUnit(u, found[1]) === null) {
      e.push(erreur("étape", msg.uniteImpossible(n, u.unite, found[0])))
      continue
    }
    parCle.set(found[0], [...(parCle.get(found[0]) ?? []), u])
  }
  return parCle
}

// Les quantités écrites dans le texte d'une étape, rattachées aux ingrédients qu'elle consomme.
function citations(texte: string, parCle: Map<string, Usage[]>, cat: Catalog): Citation[] {
  return [...texte.matchAll(CITEE)].flatMap((c) => {
    const suite = ` ${norm(c[4])} `
    const cle = [...parCle.keys()].find((k) => [k, ...(cat[k].alias ?? [])].some((nom) => commence(suite, nom)))
    if (!cle) return []
    const [unite, facteur] = FACTEUR[c[3].toLowerCase()] ?? [c[3].toLowerCase(), 1]
    const valeur = Number(c[1].replace(/[  ]/g, "") + (c[2] ? `.${c[2]}` : "")) * facteur
    return [{ cle, unite, valeur, texte: `${c[0].slice(0, c[0].indexOf(c[4]))}${cle}`, debut: c.index, fin: c.index + c[0].indexOf(c[3], c[1].length) + c[3].length }]
  })
}

// Une quantité écrite est le total de l'étape, la part d'une recette, ou un morceau de part (« 5 ml pour le plat, 15 ml dans la sauce ») : seules restent celles qui ne tombent sur rien.
function fausses(cs: Citation[], parCle: Map<string, Usage[]>): { c: Citation; parts: number[] }[] {
  return [...Map.groupBy(cs, (c) => `${c.cle}|${c.unite}`).values()].flatMap((g) => {
    const parts = parCle.get(g[0].cle)!.filter((u) => u.unite === g[0].unite).map((u) => u.qte)
    const cibles = [parts.reduce((a, b) => a + b, 0), ...parts]
    const seules = g.filter((c) => !cibles.some((q) => proche(c.valeur, q)))
    return parts.length && seules.length && !cibles.some((q) => proche(seules.reduce((a, c) => a + c.valeur, 0), q)) ? seules.map((c) => ({ c, parts })) : []
  })
}

// Le déroulé orchestré redonne exactement chaque liste d'ingrédients, avec la coupe de chaque recette dans une étape partagée et des quantités écrites justes.
export function sessionErrors(m: Menu, cat: Catalog): Probleme[] {
  const steps = m.session ?? []
  if (!steps.some((st) => st.utilise)) return []
  const e: Probleme[] = []
  const plats = new Map(m.plats.map((p) => [p.id, p]))
  const consomme = new Map<string, number>()
  const vus = new Set<string>()
  steps.forEach((st, i) => {
    const n = i + 1
    for (const dep of st.apres ?? []) if (!vus.has(dep)) e.push(erreur("étape", msg.dependance(n, dep)))
    if (st.id) vus.add(st.id)
    if ((st.actif ?? 0) > 15) e.push(erreur("étape", msg.tropActive(n, st.actif as number)))
    const parCle = parCleDe(st, n, plats, cat, e)
    for (const [cle, us] of parCle) {
      for (const u of us) consomme.set(`${u.plat}|${cle}`, (consomme.get(`${u.plat}|${cle}`) ?? 0) + toUnit(u, cat[cle])!)
      const recettes = new Set(us.map((u) => u.plat)).size
      // une recette a sa coupe, une autre non : on ne sait pas comment couper sa part
      if (recettes > 1 && us.some((u) => !u.coupe.trim()) && us.some((u) => u.coupe.trim())) e.push(erreur("étape", msg.sansCoupe(n, cle, recettes)))
    }
    for (const { c, parts } of fausses(citations(st.texte, parCle, cat), parCle))
      e.push(erreur("étape", msg.fausseQuantite(n, c.texte, parts.map((q) => `${short(q)} ${c.unite}`).join(" + "))))
  })
  for (const p of m.plats) {
    for (const l of p.ingredients) {
      const found = lookup(cat, l.nom)
      const voulu = found ? toUnit(l, found[1]) : null
      if (!found || voulu === null) continue
      const fait = consomme.get(`${p.id}|${found[0]}`) ?? 0
      const dire = (q: number) => (found[1].unite === "piece" ? pieces(q) : `${short(q)} ${found[1].unite}`)
      if (Math.abs(fait - voulu) > Math.max(voulu * 0.02, found[1].unite === "piece" ? 0.15 : 2)) e.push(erreur("équilibre", msg.utilise(p.nom, found[0], dire(fait), dire(voulu))))
    }
  }
  return e
}

import { round2 } from "./commun.ts"
import { est } from "./echange.ts"
import { structurer } from "./etapes.ts"
import { etapes as msg } from "./messages/etapes.ts"
import { http } from "./messages/http.ts"
import { enFrancais } from "./messages.ts"
import type { Texte } from "./messages.ts"
import type { Choix } from "./planning.ts"
import type { Menu, Moment, Plat, Step } from "./types.ts"

// Un plat du plan validé pas encore commencé change de recette ou quitte la semaine ; le reste du plan, de la session et des coches ne bouge pas.

const siennes = (s: Step[], id: string) => s.filter((e) => e.pour.includes(id))

const commencee = (m: Menu, id: string) => siennes(m.session ?? [], id).some((e) => e.fait)
const partagee = (m: Menu, id: string) => siennes(m.session ?? [], id).some((e) => e.pour.length > 1) || (m.preparations ?? []).some((x) => id in x.repartition)
export const dejaLa = (m: Menu, par: Choix | null) => m.plats.find((x) => x.id === par?.id)?.nom

// ce qui empêche de toucher au plat : commencé, mêlé à un autre plat (ancien déroulé commun, préparation partagée), ou remplacé par un plat déjà là
function bloque(m: Menu, p: Plat, par: Choix | null): Texte | null {
  if (commencee(m, p.id)) return msg.commencee(p.nom)
  if (partagee(m, p.id)) return msg.partagee(p.nom)
  const la = dejaLa(m, par)
  return la ? msg.dejaAuPlan(la) : null
}

// la recette prend les repas, les portions et les mangeurs du plat qu'elle remplace
export const servie = (p: Plat, c: Choix): Plat => ({
  ...p,
  id: c.id,
  nom: c.nom,
  description: c.description,
  cuisine: c.cuisine,
  frigo_jours: c.frigo_jours,
  congelable: c.congelable,
  froid: c.froid ?? false,
  ingredients: c.ingredients.map((l) => ({ ...l, qte: round2((l.qte * p.portions) / c.portions) })),
  rangement: c.rangement,
  jour_j: c.jour_j,
  cuit: undefined,
  retire: undefined,
})

type NonCouvert = NonNullable<Menu["non_couverts"]>[number]
const ajoute = (liste: NonCouvert[], n: NonCouvert) => {
  const deja = liste.find((x) => x.jour === n.jour && x.moment === n.moment)
  if (deja) deja.mangeurs = [...deja.mangeurs, ...n.mangeurs].sort()
  else liste.push(n)
}

// retiré, ses repas redeviennent sans plat pour ceux qu'il servait
function decouverts(m: Menu, p: Plat): NonCouvert[] {
  const liste = (m.non_couverts ?? []).map((n) => ({ ...n }))
  const repas = (p.repas ?? []) as Moment[]
  const mangeurs = p.mangeurs ?? []
  p.jours.forEach((jour, k) => ajoute(liste, { jour, moment: repas[k], mangeurs: mangeurs[k] ?? [] }))
  return liste.sort((a, b) => a.jour - b.jour || a.moment.localeCompare(b.moment))
}

// le repas d'un plat retiré n'est plus à garder tel quel : un nouveau plan peut le servir
const echangesSans = (m: Menu, p: Plat) => m.echanges?.filter((r) => !p.jours.some((jour, k) => est(r, { jour, moment: p.repas?.[k] })))

export const etapesDe = (c: Choix): Step[] => (c.etapes ?? []).map((e) => ({ texte: e.texte, min: e.min, ...structurer(e.texte), pour: [c.id], fait: false }))

// ses étapes prennent la place des anciennes dans la session, à la position de la première
function session(s: Step[], id: string, par: Choix | null): Step[] {
  const debut = s.findIndex((e) => e.pour.includes(id))
  const nouvelles = par ? etapesDe(par) : []
  const reste = s.filter((e) => !e.pour.includes(id))
  const ou = debut < 0 ? reste.length : s.slice(0, debut).filter((e) => !e.pour.includes(id)).length
  return [...reste.slice(0, ou), ...nouvelles, ...reste.slice(ou)]
}

export const avecPlats = (m: Menu, plats: Plat[]) => ({ ...m, plats, params: { ...m.params, plats: plats.length, portions: plats.reduce((n, x) => n + x.portions, 0) } })

const change = (m: Menu, p: Plat, par: Choix): Menu => ({
  ...avecPlats(m, m.plats.map((x) => (x.id === p.id ? servie(x, par) : x))),
  session: session(m.session ?? [], p.id, par),
  ...(m.combles ? { combles: m.combles.map((c) => (c.plat === p.id ? { ...c, plat: par.id } : c)) } : {}),
})

const retire = (m: Menu, p: Plat): Menu => ({
  ...avecPlats(m, m.plats.filter((x) => x.id !== p.id)),
  session: session(m.session ?? [], p.id, null),
  non_couverts: decouverts(m, p),
  echanges: echangesSans(m, p),
  combles: m.combles?.filter((c) => c.plat !== p.id),
})

export function remplacerPlatT(m: Menu, id: string, par: Choix | null): { menu: Menu; erreurs: Texte[] } {
  // un plat retiré n'a plus que des repas mangés
  const p = m.plats.find((x) => x.id === id && !x.retire)
  if (!p) return { menu: m, erreurs: [http.recetteAbsentePlan()] }
  const erreur = bloque(m, p, par)
  return erreur ? { menu: m, erreurs: [erreur] } : { menu: par ? change(m, p, par) : retire(m, p), erreurs: [] }
}

export function remplacerPlat(m: Menu, id: string, par: Choix | null): { menu: Menu; erreurs: string[] } {
  const r = remplacerPlatT(m, id, par)
  return { menu: r.menu, erreurs: enFrancais(r.erreurs) }
}

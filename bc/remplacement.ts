import { round2 } from "./commun.ts"
import { dejaCuit } from "./cuits.ts"
import { est } from "./echange.ts"
import { structurer } from "./etapes.ts"
import { etapes as msg } from "./messages/etapes.ts"
import { http } from "./messages/http.ts"
import { enFrancais } from "./messages.ts"
import type { Texte } from "./messages.ts"
import { modifier } from "./modifier.ts"
import { passesDe, servicesDe } from "./passe.ts"
import type { Choix } from "./planning.ts"
import { avecPlats } from "./plats.ts"
import type { Menu, Plat, Step } from "./types.ts"

// Un plat du plan validé pas encore commencé change de recette ou quitte la semaine ; le reste du plan, de la session et des coches ne bouge pas.

const siennes = (s: Step[], id: string) => s.filter((e) => e.pour.includes(id))

const commencee = (m: Menu, id: string) => siennes(m.session ?? [], id).some((e) => e.fait)
const partagee = (m: Menu, id: string) => siennes(m.session ?? [], id).some((e) => e.pour.length > 1) || (m.preparations ?? []).some((x) => id in x.repartition)
export const dejaLa = (m: Menu, par: Choix | null): Texte | null => m.plats.filter((x) => x.id === par?.id).map((x) => msg.dejaAuPlan(x.nom))[0] ?? null

// tous ses repas sont passés : il n'y a plus rien à en changer
const fini = (p: Plat, debut: number) => passesDe(p, debut).length > 0 && passesDe(p, debut).length === servicesDe(p).length

// ce qui empêche de toucher au plat : mangé, commencé, mêlé à un autre plat (ancien déroulé commun, préparation partagée), ou remplacé par un plat déjà là
function bloque(m: Menu, p: Plat, par: Choix | null, debut: number): Texte | null {
  if (fini(p, debut)) return msg.platMange(p.nom)
  if (commencee(m, p.id)) return msg.commencee(p.nom)
  if (partagee(m, p.id)) return msg.partagee(p.nom)
  return dejaLa(m, par)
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
  ajoute: undefined,
  remis: undefined,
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
  for (const x of servicesDe(p)) ajoute(liste, { ...x.r, mangeurs: x.mangeurs })
  return liste.sort((a, b) => a.jour - b.jour || a.moment.localeCompare(b.moment))
}

// le repas d'un plat retiré n'est plus à garder tel quel : un nouveau plan peut le servir
const echangesSans = (m: Menu, p: Plat) => m.echanges?.filter((r) => !servicesDe(p).some((x) => est(r, x.r)))

export const etapesDe = (c: Choix): Step[] => (c.etapes ?? []).map((e) => ({ texte: e.texte, min: e.min, ...structurer(e.texte), pour: [c.id], fait: false }))

// ses étapes prennent la place des anciennes dans la session, à la position de la première
function session(s: Step[], id: string, par: Choix | null): Step[] {
  const debut = s.findIndex((e) => e.pour.includes(id))
  const nouvelles = par ? etapesDe(par) : []
  const reste = s.filter((e) => !e.pour.includes(id))
  const ou = debut < 0 ? reste.length : s.slice(0, debut).filter((e) => !e.pour.includes(id)).length
  return [...reste.slice(0, ou), ...nouvelles, ...reste.slice(ou)]
}

const change = (m: Menu, p: Plat, par: Choix, debut: number): Menu => ({
  ...avecPlats(m, m.plats.map((x) => (x.id === p.id ? { ...servie(x, par), ...(p.ajoute || dejaCuit(m, p, debut) ? { ajoute: true as const } : {}) } : x))),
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

const changePlat = (m: Menu, p: Plat, par: Choix | null, debut: number) => (par ? change(m, p, par, debut) : retire(m, p))

// debut : le créneau du prochain repas du plan ; le plat change à ceux qui restent
export function remplacerPlatT(m: Menu, id: string, par: Choix | null, debut = 0): { menu: Menu; erreurs: Texte[] } {
  return modifier(m, debut, par?.id, (m) => {
    const p = m.plats.find((x) => x.id === id && !x.retire)
    if (!p) return { menu: m, erreurs: [http.recetteAbsentePlan()] }
    const erreur = bloque(m, p, par, debut)
    return erreur ? { menu: m, erreurs: [erreur] } : { menu: changePlat(m, p, par, debut), erreurs: [] }
  })
}

export function remplacerPlat(m: Menu, id: string, par: Choix | null): { menu: Menu; erreurs: string[] } {
  const r = remplacerPlatT(m, id, par)
  return { menu: r.menu, erreurs: enFrancais(r.erreurs) }
}

import { momentT, nomDuJourT } from "./calendrier.ts"
import { EPS } from "./commun.ts"
import { boites, garde } from "./conservation.ts"
import { etapes as msg } from "./messages/etapes.ts"
import { enFrancais, t } from "./messages.ts"
import type { Texte } from "./messages.ts"
import type { Catalog, Menu, Moment } from "./types.ts"

export type Repas = { jour: number; moment: Moment }

const nom = (m: Menu, r: Repas) => {
  const [jour, moment] = [nomDuJourT(m, r.jour), momentT(r.moment)]
  return t(`${jour.fr} ${moment.fr}`, `${jour.en} ${moment.en}`)
}
export const est = (r: Repas, s: { jour: number; moment?: string }) => s.jour === r.jour && s.moment === r.moment

// qui mange à ce repas : les servis et ceux qui restent sans plat
export const presents = (m: Menu, r: Repas) =>
  [
    ...m.plats.flatMap(({ jours, repas = [], mangeurs = [] }) => jours.flatMap((jour, k) => (est(r, { jour, moment: repas[k] }) ? mangeurs[k] : []))),
    ...(m.non_couverts ?? []).filter((n) => est(r, n)).flatMap((n) => n.mangeurs),
  ]
    .sort()
    .join("+")

// tous les repas du plan, servis ou restés vides, une fois chacun
export const repasDe = (m: Menu): Repas[] => {
  const tous = [...m.plats.flatMap((p) => p.jours.map((jour, k) => ({ jour, moment: (p.repas as Moment[])[k] }))), ...(m.non_couverts ?? []).map(({ jour, moment }) => ({ jour, moment }))]
  return tous.filter((r, i) => tous.findIndex((x) => est(r, x)) === i).sort((a, b) => a.jour - b.jour || a.moment.localeCompare(b.moment))
}

// un plan d'avant le lot 3 ne dit pas qui mange à quel repas
const ancien = (p: Menu["plats"][number]) => !p.mangeurs || !p.repas

// un plat retiré de la semaine n'a plus que des repas mangés
const sertA = (p: Menu["plats"][number], r: Repas) => p.jours.some((jour, k) => est(r, { jour, moment: p.repas?.[k] }))
const mange = (m: Menu, rs: Repas[]) => m.plats.filter((p) => p.retire).find((p) => rs.some((r) => sertA(p, r)))

// ce qui part au congélateur ne change pas : les boîtes sont prévues, peut-être déjà faites
function congelation(m: Menu, menu: Menu, cat: Catalog): Texte[] {
  const avant = boites(m, cat).plats
  return boites(menu, cat).plats.flatMap((x, k) => {
    const p = m.plats[k]
    if (Math.abs(x.congeler - avant[k].congeler) < EPS) return []
    if (!p.congelable) return [msg.neSeCongelePas(p.nom, garde(p, cat))]
    return [msg.congelationChange(p.nom, avant[k].congeler, x.congeler)]
  })
}

// les deux repas changent de place, et rien d'autre
export function permuter(m: Menu, a: Repas, b: Repas): Menu {
  const vers = (r: Repas): Repas => (est(a, r) ? b : est(b, r) ? a : r)
  return {
    ...m,
    plats: m.plats.map((p) => {
      const ou = p.jours.map((jour, k) => vers({ jour, moment: (p.repas as Moment[])[k] }))
      return { ...p, jours: ou.map((r) => r.jour), repas: ou.map((r) => r.moment) }
    }),
    non_couverts: (m.non_couverts ?? []).map((n) => ({ ...n, ...vers(n) })),
    ...(m.combles ? { combles: m.combles.map((c) => ({ ...c, ...vers(c) })) } : {}),
  }
}

function refus(m: Menu, a: Repas, b: Repas): Texte | null {
  if (m.plats.some(ancien)) return msg.planTropAncien()
  const fini = mange(m, [a, b])
  if (fini) return msg.repasMange(fini.nom)
  return presents(m, a) === presents(m, b) ? null : msg.pasMemesPersonnes(nom(m, a), nom(m, b))
}

// Échange deux repas du plan servi : mêmes plats, mêmes portions, donc mêmes courses et même déroulé de session.
// Refusé (erreurs non vides) si les présents diffèrent (une portion par personne et par repas) ou si ce qui part au congélateur changerait.
export function echangerT(m: Menu, a: Repas, b: Repas, cat: Catalog): { menu: Menu; erreurs: Texte[] } {
  const erreur = refus(m, a, b)
  if (erreur) return { menu: m, erreurs: [erreur] }
  // retenus : un plan refait plus tard les remet à leur place (bc/reprise.ts)
  const echanges = [...(m.echanges ?? []), ...[a, b].filter((r) => !m.echanges?.some((x) => est(r, x)))]
  const menu: Menu = { ...permuter(m, a, b), echanges }
  return { menu, erreurs: congelation(m, menu, cat) }
}

export function echanger(m: Menu, a: Repas, b: Repas, cat: Catalog): { menu: Menu; erreurs: string[] } {
  const r = echangerT(m, a, b, cat)
  return { menu: r.menu, erreurs: enFrancais(r.erreurs) }
}

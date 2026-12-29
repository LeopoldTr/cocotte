import { avantCuisson } from "./conservation.ts"
import { est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { dateDeCuisson, dateDuJourDuPlan } from "./jour-de-cuisson.ts"
import { etapes as msg } from "./messages/etapes.ts"
import type { Texte } from "./messages.ts"
import type { Choix } from "./planning.ts"
import { avecPlats, dejaLa, etapesDe, servie } from "./remplacement.ts"
import { departDuPlan } from "./semaine.ts"
import type { Mangeur, Menu, Plat } from "./types.ts"

// Un repas du plan validé où quelqu'un reste sans plat reçoit une recette, cuisinée pour ce seul repas ; le reste du plan, de la session et des coches ne bouge pas.

type Parts = Pick<Mangeur, "id" | "part">[]
// aujourdhui : la date AAAA-MM-JJ ; debut : le créneau du prochain repas dans le plan (0 : jour 1 midi)
export type Maintenant = { aujourdhui: string; debut: number }

const iso = (d: Date) => d.toISOString().slice(0, 10)
const creneau = (r: Repas) => (r.jour - 1) * 2 + Number(r.moment === "soir")

export const sansPlatA = (m: Menu, r: Repas) => m.non_couverts?.find((n) => est(r, n))?.mangeurs ?? []

// Le jour du plan où cuisiner ce repas quand la session est passée : le soir même pour un dîner, la veille pour un déjeuner ; null tant qu'elle est à venir
const soirDeCuisson = (m: Menu, r: Repas, aujourdhui: string) => (aujourdhui > iso(dateDeCuisson(m, {})) ? r.jour - Number(r.moment === "midi") : null)

const tropTard = (m: Menu, r: Repas, soir: number | null, { aujourdhui, debut }: Maintenant) => creneau(r) < debut || (soir !== null && iso(dateDuJourDuPlan(m, soir)) < aujourdhui)

function refus(m: Menu, r: Repas, par: Choix): Texte | null {
  if (!sansPlatA(m, r).length) return msg.repasServi()
  const la = dejaLa(m, par)
  return la ? msg.dejaAuPlan(la) : null
}

export function comblerT(m: Menu, r: Repas, par: Choix, personnes: Parts, quand: Maintenant): { menu: Menu; erreurs: Texte[] } {
  const soir = soirDeCuisson(m, r, quand.aujourdhui)
  const erreur = refus(m, r, par) ?? (tropTard(m, r, soir, quand) ? msg.tropTardPourCuisiner() : null)
  return erreur ? { menu: m, erreurs: [erreur] } : { menu: poser(m, r, par, sansPlatA(m, r), personnes, soir), erreurs: [] }
}

const partsDe = (ids: string[], personnes: Parts) => ids.reduce((n, id) => n + (personnes.find((p) => p.id === id)?.part ?? 1), 0)

const servis = (liste: Menu["non_couverts"], r: Repas, ids: string[]) =>
  liste?.map((n) => (est(r, n) ? { ...n, mangeurs: n.mangeurs.filter((x) => !ids.includes(x)) } : n)).filter((n) => n.mangeurs.length)

function poser(m: Menu, r: Repas, par: Choix, mangeurs: string[], personnes: Parts, soir: number | null): Menu {
  const parts = partsDe(mangeurs, personnes)
  const place = { jours: [r.jour], repas: [r.moment], parts: [parts], mangeurs: [mangeurs], portions: Math.ceil(parts), ...(soir ? { jour_cuisson: soir } : {}) }
  return {
    ...avecPlats(m, [...m.plats, servie(place as Plat, par)]),
    // à la fin : les minuteurs et les coches hors ligne désignent les étapes par leur rang
    session: [...(m.session ?? []), ...etapesDe(par)],
    non_couverts: servis(m.non_couverts, r, mangeurs),
    combles: [...(m.combles ?? []), { ...r, plat: par.id }],
  }
}

type Garde<C> = { r: Repas; par: C; mangeurs: string[] }
export type Refait<C extends Choix> = {
  choix: C[]
  personnes: Mangeur[]
  depart: number
  peut: (par: C, mangeurs: string[]) => boolean
  planifie: (choix: C[], personnes: Mangeur[]) => Menu
}

const caseDe = (r: Repas, depart: number) => ((depart - 1) * 2 + creneau(r)) % 14

// le plat choisi à la main pour ce repas y reste tant que ses mangeurs y mangent encore et que ses portions n'ont pas bougé
function garder<C extends Choix>(avant: Menu, { plat, jour, moment }: Repas & { plat: string }, o: Refait<C>): Garde<C>[] {
  const p = avant.plats.find((x) => x.id === plat)
  const mangeurs = p?.mangeurs?.flat() ?? []
  const la = (id: string) => o.personnes.some((x) => x.id === id && x.repas[caseDe({ jour, moment }, o.depart)])
  const memes = (c: C) => c.choisies === p?.portions && Math.ceil(partsDe(mangeurs, o.personnes)) === c.choisies
  // un soir de cuisson choisi depuis, après ce repas : le plat ne peut plus le servir
  const sert = (c: C) => !avantCuisson(c, jour, moment) && o.peut(c, mangeurs)
  return mangeurs.every(la) ? o.choix.filter((c) => c.id === plat && memes(c) && sert(c)).map((par) => ({ r: { jour, moment }, par, mangeurs })) : []
}

// un plan qui ne commence plus le même jour ne parle plus des mêmes repas
const gardes = <C extends Choix>(avant: Menu, o: Refait<C>) => (departDuPlan(avant, 1) === o.depart ? (avant.combles ?? []) : []).flatMap((x) => garder(avant, x, o))

// Le plan refait : les repas comblés à la main sont réservés à leur plat, les autres plats servent le reste ; null s'il n'y en a pas
export function planAvecCombles<C extends Choix>(avant: Menu | null, o: Refait<C>): Menu | null {
  const tenus = avant ? gardes(avant, o) : []
  if (!tenus.length) return null
  const reserve = (id: string, i: number) => tenus.some((g) => g.mangeurs.includes(id) && caseDe(g.r, o.depart) === i)
  const personnes = o.personnes.map((p) => ({ ...p, repas: p.repas.map((x, i) => (reserve(p.id, i) ? null : x)) }))
  const autres = o.choix.filter((c) => !tenus.some((g) => g.par.id === c.id))
  return tenus.reduce<Menu>((m, g) => poser(m, g.r, g.par, g.mangeurs, o.personnes, g.par.jour_cuisson ?? null), o.planifie(autres, personnes))
}

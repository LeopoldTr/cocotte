import { creneau, est } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { dateDeCuisson, dateDuJourDuPlan } from "./jour-de-cuisson.ts"
import { etapes as msg } from "./messages/etapes.ts"
import type { Texte } from "./messages.ts"
import type { Choix } from "./planning.ts"
import { modifier } from "./modifier.ts"
import { avecPlats } from "./plats.ts"
import { dejaLa, etapesDe, servie } from "./remplacement.ts"
import type { Mangeur, Menu, Plat } from "./types.ts"

// Un repas du plan validé où quelqu'un reste sans plat reçoit une recette, cuisinée pour ce seul repas ; le reste du plan, de la session et des coches ne bouge pas.

export type Parts = Pick<Mangeur, "id" | "part">[]
// aujourdhui : la date AAAA-MM-JJ ; debut : le créneau du prochain repas dans le plan (0 : jour 1 midi)
export type Maintenant = { aujourdhui: string; debut: number }

const iso = (d: Date) => d.toISOString().slice(0, 10)

export const sansPlatA = (m: Menu, r: Repas) => m.non_couverts?.find((n) => est(r, n))?.mangeurs ?? []

// Le jour du plan où cuisiner ce repas quand la session est passée : le soir même pour un dîner, la veille pour un déjeuner ; null tant qu'elle est à venir
const soirDeCuisson = (m: Menu, r: Repas, aujourdhui: string) => (aujourdhui > iso(dateDeCuisson(m, {})) ? r.jour - Number(r.moment === "midi") : null)

const tropTard = (m: Menu, r: Repas, soir: number | null, { aujourdhui, debut }: Maintenant) => creneau(r) < debut || (soir !== null && iso(dateDuJourDuPlan(m, soir)) < aujourdhui)

function refus(m: Menu, r: Repas, par: Choix): Texte | null {
  if (!sansPlatA(m, r).length) return msg.repasServi()
  return dejaLa(m, par)
}

export function comblerT(m: Menu, r: Repas, par: Choix, personnes: Parts, quand: Maintenant): { menu: Menu; erreurs: Texte[] } {
  const soir = soirDeCuisson(m, r, quand.aujourdhui)
  return modifier(m, quand.debut, par.id, (m) => {
    const erreur = refus(m, r, par) ?? (tropTard(m, r, soir, quand) ? msg.tropTardPourCuisiner() : null)
    return erreur ? { menu: m, erreurs: [erreur] } : { menu: poser(m, r, par, sansPlatA(m, r), personnes, soir), erreurs: [] }
  })
}

export const partsDe = (ids: string[], personnes: Parts) => ids.reduce((n, id) => n + (personnes.find((p) => p.id === id)?.part ?? 1), 0)

const servis = (liste: Menu["non_couverts"], r: Repas, ids: string[]) =>
  liste?.map((n) => (est(r, n) ? { ...n, mangeurs: n.mangeurs.filter((x) => !ids.includes(x)) } : n)).filter((n) => n.mangeurs.length)

export function poser(m: Menu, r: Repas, par: Choix, mangeurs: string[], personnes: Parts, soir: number | null): Menu {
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

import { creneau } from "./combler.ts"
import { DAY } from "./commun.ts"
import { est, permuter, presents, repasDe } from "./echange.ts"
import type { Repas } from "./echange.ts"
import { dateDeCuisson, dateDuJourDuPlan } from "./jour-de-cuisson.ts"
import { passesDe, servicesDe } from "./reserver.ts"
import { departDuPlan } from "./semaine.ts"
import type { Menu, Plat, Step } from "./types.ts"

// Une semaine déjà validée se replanifie (portions changées, plat ajouté, foyer modifié) sans perdre ce que le foyer a fait à la main : étapes cochées et repas échangés.

const cle = (e: Step) => JSON.stringify([e.pour, e.texte])

// la même étape de la même recette garde sa coche, avec qui l'a faite et quand
function reprendreEtapes(avant: Step[] = [], apres: Step[] = []): Step[] {
  const faites = Map.groupBy(avant, cle)
  return apres.map((e) => {
    const { fait, par, le } = faites.get(cle(e))?.shift() ?? {}
    return fait ? { ...e, fait, par, le } : e
  })
}

// les plats servis à un repas, « » pour un repas resté vide
const servis = (m: Menu, r: Repas) =>
  m.plats
    .filter((p) => p.jours.some((jour, k) => est(r, { jour, moment: p.repas?.[k] })))
    .map((p) => p.id)
    .sort()
    .join("+")

const dans = (rs: Repas[], r: Repas) => rs.some((x) => est(r, x))

// chacun y retrouve déjà le plat qu'il y avait ; un autre plat a pu s'ajouter pour qui n'en avait pas
const toujoursServi = (avant: Menu, menu: Menu, r: Repas) => {
  const de = (m: Menu) => m.plats.flatMap(servicesDe).filter((x) => est(r, x.r)).flatMap((x) => x.mangeurs.map((id) => `${x.plat} ${id}`))
  const ici = new Set(de(menu))
  return servis(avant, r) !== "" && de(avant).every((x) => ici.has(x))
}

// un repas que le nouveau plan laisse vide ne se remplit pas en vidant un repas plus proche
const videPlusTot = (menu: Menu, r: Repas, x: Repas) => servis(menu, r) === "" && (x.jour - r.jour || x.moment.localeCompare(r.moment)) < 0

// le plan où le repas r retrouve le plat qu'on y avait mis, pris à un repas où ce plan le sert ; null si aucun ne convient
function remettre(avant: Menu, menu: Menu, r: Repas, gardes: Repas[], valable: (m: Menu) => boolean): Menu | null {
  const [voulu, ici] = [servis(avant, r), servis(menu, r)]
  if (ici === voulu || toujoursServi(avant, menu, r)) return menu
  // d'abord le repas qui attendait lui-même ce qu'on lui rend, puis un repas qu'on n'a jamais échangé
  const rang = (x: Repas) => (servis(avant, x) === ici ? 0 : 1 + Number(dans(avant.echanges ?? [], x)))
  const essais = repasDe(menu).filter((x) => servis(menu, x) === voulu && !dans(gardes, x) && !videPlusTot(menu, r, x) && presents(menu, x) === presents(menu, r))
  return essais.sort((x, y) => rang(x) - rang(y)).map((x) => permuter(menu, r, x)).find(valable) ?? null
}

// passé, le nouveau plan l'a gardé ; un plat retiré, lui, ne revient pas
const dejaGarde = (avant: Menu, menu: Menu, r: Repas) => (servis(avant, r) === servis(menu, r) ? menu : null)

// un plan qui ne commence plus le même jour ne parle plus des mêmes repas
const aRemettre = (avant: Menu, apres: Menu) => (departDuPlan(avant, 1) === departDuPlan(apres, 1) ? (avant.echanges ?? []) : [])

// Chaque repas échangé retrouve son plat ; un plat parti, ou qui ne tiendrait pas jusque-là, laisse le repas au nouveau plan.
function reprendreEchanges(avant: Menu, apres: Menu, valable: (m: Menu) => boolean, debut: number): Menu {
  const echanges: Repas[] = []
  // un repas passé ne donne pas son plat
  const passes = repasDe(apres).filter((x) => creneau(x) < debut)
  const garder = (menu: Menu, r: Repas) => (creneau(r) < debut ? dejaGarde(avant, menu, r) : remettre(avant, menu, r, [...echanges, ...passes], valable))
  let menu = apres
  for (const r of aRemettre(avant, apres)) {
    const remis = garder(menu, r)
    if (!remis) continue
    menu = remis
    echanges.push(r)
  }
  return echanges.length ? { ...menu, echanges } : menu
}

const commence = (m: Menu, id: string) => !!m.session?.some((e) => e.fait && e.pour.includes(id))

// un plat déjà servi, ou dont une étape est cochée, est déjà cuisiné : replanifier en cours de semaine ne le rajeunit pas ; les autres se cuisinent au jour du nouveau plan
function dejaCuits(avant: Menu, apres: Menu, debut: number): Menu {
  const cuit = (p: Plat) => Math.round((dateDeCuisson(avant, p).getTime() - dateDuJourDuPlan(apres, 1).getTime()) / DAY) + 1
  return {
    ...apres,
    plats: apres.plats.map((p) => {
      const ancien = avant.plats.find((x) => x.id === p.id && (commence(avant, x.id) || passesDe(x, debut).length > 0))
      // un soir choisi depuis passe devant
      return ancien && !p.jour_cuisson ? { ...p, cuit: cuit(ancien) } : p
    }),
  }
}

// valable : le plan obtenu ne bloque rien de plus ; debut : le créneau du prochain repas
export function reprendre(avant: Menu | null, apres: Menu, valable: (m: Menu) => boolean, debut: number): Menu {
  if (!avant) return apres
  const menu = reprendreEchanges(avant, dejaCuits(avant, apres, debut), valable, debut)
  return { ...menu, session: reprendreEtapes(avant.session, menu.session) }
}

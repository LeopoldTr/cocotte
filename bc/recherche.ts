// Chercher une sélection qui tient : quand un repas reste sans plat ou que le budget déborde, remplacer le plat fautif, puis repartir
// d'une autre combinaison, avant de renoncer en disant ce qui bloque.
import { momentT, nomDuJourT } from "./calendrier.ts"
import { msgRecherche as msg } from "./messages/recherche.ts"
import { t } from "./messages.ts"
import type { Texte } from "./messages.ts"
import { repartir } from "./planning.ts"
import type { Probleme } from "./problemes.ts"
import type { Menu } from "./types.ts"

export type PlatCandidat = { id: string; congelable: boolean; frigo_jours: number; cout_portion: number }
export type Choisi<P> = { plat: P; portions: number }
export type Essai = { menu: Menu; cout: number; bloquantes: Probleme[] }
export type Recherche<P> = {
  objectif: number
  // les multiples de portions possibles, le premier d'abord
  pas: number[]
  budget: number
  evaluer: (choix: Choisi<P>[]) => Essai
}
type Tentative<P> = { choix: Choisi<P>[]; essai: Essai; manques: number; surplus: number }

// au-delà, chercher plus coûte plus que ça ne rapporte : une évaluation prend quelques millisecondes
const ESSAIS_MAX = 600

// les répartitions à essayer : celle d'avant d'abord, puis un autre multiple (demi-parts), puis une portion de plus par pas (miettes)
const repartitions = (o: { objectif: number; pas: number[] }, n: number) => [...o.pas.map((p) => repartir(o.objectif, n, p)), ...o.pas.map((p) => repartir(o.objectif + p, n, p))]

const manquesDe = (e: Essai) => e.bloquantes.length + (e.menu.non_couverts ?? []).reduce((s, x) => s + x.mangeurs.length, 0)
// d'abord servir tout le monde, ensuite tenir le budget
const mieux = <P>(a: Tentative<P>, b: Tentative<P>) => a.manques - b.manques || a.surplus - b.surplus
const tient = <P>(x: Tentative<P>) => x.manques === 0 && x.surplus === 0

function essayer<P extends PlatCandidat>(o: Recherche<P>, plats: P[], parts: number[]): Tentative<P> {
  const choix = plats.map((plat, i) => ({ plat, portions: parts[i] }))
  const essai = o.evaluer(choix)
  return { choix, essai, manques: manquesDe(essai), surplus: Math.max(0, essai.cout - o.budget) }
}

type Tenter<P> = (plats: P[]) => Tentative<P> | null

// la meilleure répartition de ces plats ; null une fois les essais épuisés
function evaluateur<P extends PlatCandidat>(o: Recherche<P>): Tenter<P> {
  let essais = 0
  return (plats) => {
    let meilleure: Tentative<P> | null = null
    for (const parts of repartitions(o, plats.length)) {
      if (essais++ >= ESSAIS_MAX) break
      const x = essayer(o, plats, parts)
      meilleure = meilleureDe(meilleure, x)
      if (tient(x)) break
    }
    return meilleure
  }
}

const meilleureDe = <P>(a: Tentative<P> | null, b: Tentative<P>) => (a && mieux(a, b) <= 0 ? a : b)

// le plat le plus probablement fautif d'abord : sans plat à un repas, celui qui se garde le moins ; sinon le plus cher
function fautifs<P extends PlatCandidat>(x: Tentative<P>) {
  const plats = x.choix.map((c) => c.plat).toReversed()
  if (!x.manques) return plats.sort((a, b) => b.cout_portion - a.cout_portion)
  return plats.sort((a, b) => Number(a.congelable) - Number(b.congelable) || a.frigo_jours - b.frigo_jours)
}

// un plat remplacé : par un congelable d'abord s'il manque des repas, par un moins cher s'il n'y a que le budget
function* remplacements<P extends PlatCandidat>(x: Tentative<P>, reserve: P[]) {
  const plats = x.choix.map((c) => c.plat)
  const libres = reserve.filter((r) => !plats.includes(r))
  const ordre = x.manques ? libres.toSorted((a, b) => Number(b.congelable) - Number(a.congelable)) : libres
  const convient = (r: P, fautif: P) => x.manques > 0 || r.cout_portion < fautif.cout_portion
  for (const fautif of fautifs(x)) for (const r of ordre.filter((r) => convient(r, fautif))) yield plats.map((p) => (p === fautif ? r : p))
}

// les sélections voisines : un plat remplacé, sinon retiré
function* voisines<P extends PlatCandidat>(x: Tentative<P>, reserve: P[], min: number) {
  yield* remplacements(x, reserve)
  const plats = x.choix.map((c) => c.plat)
  if (plats.length > min) for (const fautif of fautifs(x)) yield plats.filter((p) => p !== fautif)
}

// la première voisine strictement meilleure
function progres<P extends PlatCandidat>(x: Tentative<P>, reserve: P[], min: number, tenter: Tenter<P>) {
  for (const plats of voisines(x, reserve, min)) {
    const y = tenter(plats)
    if (!y) return null
    if (mieux(y, x) < 0) return y
  }
  return null
}

// descend de voisine en voisine, tant qu'il y en a une meilleure
function ameliorer<P extends PlatCandidat>(depart: Tentative<P>, reserve: P[], min: number, tenter: Tenter<P>) {
  let x = depart
  while (!tient(x)) {
    const y = progres(x, reserve, min, tenter)
    if (!y) break
    x = y
  }
  return x
}

function depuis<P extends PlatCandidat>(o: Recherche<P>, depart: P[], reserve: P[], min: number) {
  const tenter = evaluateur(o)
  const premier = tenter(depart)
  return premier && ameliorer(premier, reserve, min, tenter)
}

const echec = <P>(x: Tentative<P> | null, budget: number) => ({ blocage: x ? blocage(x, budget) : msg.aucuneRecette() })

// Depuis chaque départ, puis ses voisines. Jamais moins de `min` plats : une semaine de un à trois plats énormes n'en est pas une.
export function chercher<P extends PlatCandidat>(o: Recherche<P>, departs: P[][], reserve: P[], min: number): { choix: Choisi<P>[] } | { blocage: Texte } {
  let meilleure: Tentative<P> | null = null
  for (const depart of departs.filter((d) => d.length >= Math.max(1, min))) {
    const x = depuis(o, depart, reserve, min)
    if (!x) continue
    if (tient(x)) return { choix: x.choix }
    meilleure = meilleureDe(meilleure, x)
  }
  return echec(meilleure, o.budget)
}

// la contrainte que la meilleure tentative n'arrive pas à tenir
function blocage<P>({ essai }: Tentative<P>, budget: number): Texte {
  if (essai.bloquantes.length) return essai.bloquantes[0].textes
  const repas = (essai.menu.non_couverts ?? []).map((x) => {
    const [jour, moment] = [nomDuJourT(essai.menu, x.jour), momentT(x.moment)]
    return t(`${jour.fr} ${moment.fr}`, `${jour.en} ${moment.en}`)
  })
  return repas.length ? msg.repas(t(repas.map((r) => r.fr).join(", "), repas.map((r) => r.en).join(", "))) : msg.budget(budget, essai.cout)
}

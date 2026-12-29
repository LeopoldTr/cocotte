import type { AvisFoyer } from "./avis.ts"

// L'ordre dans lequel la semaine proposée puise ses plats : les goûts du foyer d'abord, puis le reste du catalogue.
export type Candidat = { id: string; cuisine: string; avis_foyer: AvisFoyer; top: boolean; bof: boolean; passee: boolean; catalogue: boolean; deja_cuisinee: boolean; evitee?: boolean }

// aimée par quelqu'un du foyer (match ou à convaincre) et jamais cuisinée : l'envie du moment, que la semaine proposée sert avant tout le reste
export const aEssayer = (c: Candidat) => c.avis_foyer !== null && !c.deja_cuisinee

const RANG_AVIS = { match: 0, a_convaincre: 1, aucun: 3 }
// un plat que quelqu'un préfère éviter passe après tous les autres, sauf si quelqu'un du foyer l'a aimé
const evitement = (c: Candidat) => (c.evitee && c.avis_foyer === null ? 5 : 0)
const rang = (c: Candidat) => Math.min(RANG_AVIS[c.avis_foyer ?? "aucun"], c.top ? 1 : 3, c.catalogue ? 2 : 3) - 2 * Number(aEssayer(c)) + evitement(c)

// Avec une envie, son rang (0 à 1, parmi les recettes du foyer) passe devant les goûts : un favori de l'envie reste devant, mais une recette du catalogue
// très marquée sur l'envie passe devant un favori qui ne l'est pas. Une recette pas encore notée compte au milieu.
const POIDS_GOUTS = 0.2
const cle = (c: Candidat, envie?: (id: string) => number | undefined) => (envie ? POIDS_GOUTS * rang(c) - (envie(c.id) ?? 0.5) : rang(c))

// une recette notée bof ou passée par quelqu'un sans être aimée n'est pas proposée ; à rang égal, le goût appris du foyer (bc/gouts.ts) départage, puis l'ordre reçu
export function classer<T extends Candidat>(cs: T[], envie?: (id: string) => number | undefined, gout: (id: string) => number = () => 0): T[] {
  return cs.filter((c) => !c.bof && !(c.passee && c.avis_foyer === null)).sort((a, b) => cle(a, envie) - cle(b, envie) || gout(b.id) - gout(a.id))
}

// un rôle que la semaine doit tenir selon le foyer (des plats pour les boîtes quand quelqu'un emporte son repas) : n plats qui conviennent
export type Role<T> = { id: string; n: number; convient: (c: T) => boolean }

// k plats : d'abord, dans l'ordre reçu, ceux des rôles dus, puis les autres en variant les cuisines (une cuisine déjà prise passe après, sans être exclue)
export function composer<T extends Candidat>(cs: T[], k: number, roles: Role<T>[] = []) {
  const pris: T[] = []
  const role: Record<string, string> = {}
  for (const r of roles)
    for (const c of cs.filter((x) => !pris.includes(x) && r.convient(x)).slice(0, Math.max(0, Math.min(r.n, k - pris.length)))) {
      pris.push(c)
      role[c.id] = r.id
    }
  const reste = cs.filter((c) => !pris.includes(c))
  const vues = new Set(pris.map((c) => c.cuisine))
  const nouvelles = reste.filter((c, i) => !vues.has(c.cuisine) && reste.findIndex((d) => d.cuisine === c.cuisine) === i)
  return { plats: [...pris, ...nouvelles, ...reste.filter((c) => !nouvelles.includes(c))].slice(0, k), role }
}

export const varier = <T extends Candidat>(cs: T[], k: number): T[] => composer(cs, k).plats

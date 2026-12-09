import { momentT, nomDuJourT } from "./calendrier.ts"
import { EPS } from "./commun.ts"
import { garde } from "./conservation.ts"
import { msgCheck as msg } from "./messages/check.ts"
import { alerte } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"
import { ecarts } from "./regimes.ts"
import type { Data, Mangeur, Menu, Plat } from "./types.ts"

// x mange-t-il au créneau i du plan (0 : jour 1 midi) ? Sa grille part du lundi midi
const mange = (m: Menu, x: Mangeur, i: number) => !!x.repas[(((m.depart ?? 1) - 1) * 2 + i) % 14]

// Les parts servables de p du créneau debut au soir du jour fin, à ceux qui peuvent la manger
function partsServables(m: Menu, d: Data, p: Plat, mangeurs: Mangeur[], debut: number, fin: number) {
  const peuvent = mangeurs.filter((x) => !ecarts(p.ingredients, [x], d.catalog).some((e) => e.type === "exclu"))
  let parts = 0
  for (let i = debut; i < fin * 2; i++) parts += peuvent.reduce((s, x) => s + (mange(m, x, i) ? x.part : 0), 0)
  return parts
}

// un soir avant le premier repas servi d'une semaine planifiée en cours de route est déjà passé
function soirPasse(m: Menu, p: Plat, j: number): Probleme[] {
  const premier = m.premier_repas
  return premier && j < premier.jour ? [alerte("soir", msg.soirPasse(p.nom, nomDuJourT(m, j), nomDuJourT(m, premier.jour), momentT(premier.moment)))] : []
}

function soirMalChoisi(m: Menu, d: Data, p: Plat, mangeurs: Mangeur[], j: number): Probleme[] {
  const diner = (j - 1) * 2 + 1
  if (!mangeurs.some((x) => mange(m, x, diner))) return [alerte("soir", msg.soirSansDiner(p.nom, nomDuJourT(m, j)))]
  const fin = p.congelable ? 7 : Math.min(7, j + garde(p, d.catalog))
  const parts = partsServables(m, d, p, mangeurs, diner, fin)
  return parts < p.portions - EPS ? [alerte("soir", msg.soirTropPeuDeRepas(p.nom, nomDuJourT(m, j), p.portions, parts, nomDuJourT(m, fin), fin < 7))] : []
}

// Un soir de cuisson qui ne sert pas : déjà passé quand la semaine est planifiée en cours de route, personne n'y dîne, ou ses portions dépassent ce qu'on peut servir de ce dîner jusqu'à la fin de sa garde (la semaine si elle se congèle)
export function soirsMalChoisis(m: Menu, d: Data): Probleme[] {
  // les repas de chacun ne sont connus que du foyer de l'API, pas du fichier de la CLI
  const mangeurs = (d.foyer.personnes ?? []).filter((p): p is Mangeur => Array.isArray((p as Partial<Mangeur>).repas))
  if (!mangeurs.length) return []
  const soir = (p: Plat, j: number) => {
    const passe = soirPasse(m, p, j)
    return passe.length ? passe : soirMalChoisi(m, d, p, mangeurs, j)
  }
  return m.plats.flatMap((p) => (p.jour_cuisson ? soir(p, p.jour_cuisson) : []))
}

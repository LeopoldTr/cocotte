import { planAvecCombles } from "./combler.ts"
import type { Refait } from "./combler.ts"
import type { Choix } from "./planning.ts"
import { reprendre } from "./reprise.ts"
import { bloquantes, nouvellesBloquantes } from "./semaine.ts"
import type { Menu, Result } from "./types.ts"

// Le plan d'une sélection en gardant ce que le foyer a arrangé à la main dans l'ancien ; l'aperçu et la validation passent par ici, pour montrer la même semaine.
// plan : avant de reprendre échanges et coches, ce qui bloque s'y lit
export function replanifier<C extends Choix>(avant: Menu | null, o: Refait<C>, verifie: (menu: Menu) => Result): { plan: Menu; menu: Menu } {
  const simple = o.planifie(o.choix, o.personnes)
  const comble = planAvecCombles(avant, o)
  // les repas comblés à leur place, tant que rien n'y bloque
  const plan = comble && !bloquantes(verifie(comble).errors).length ? comble : simple
  // l'âge des plats compté depuis la session, comme le plan lui-même, même en cours de semaine
  const erreursDe = (menu: Menu) => verifie({ ...menu, premier_repas: undefined }).errors
  const deja = erreursDe(plan)
  return { plan, menu: reprendre(avant, plan, (x) => nouvellesBloquantes(deja, erreursDe(x)).length === 0) }
}

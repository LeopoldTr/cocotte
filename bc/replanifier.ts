import { entame } from "./passe.ts"
import type { Choix } from "./planning.ts"
import { reprendre } from "./reprise.ts"
import { plansFideles } from "./reserver.ts"
import type { Refait } from "./reserver.ts"
import { bloquantes, nouvellesBloquantes } from "./semaine.ts"
import type { Menu, Result } from "./types.ts"

// Le premier plan fidèle que rien ne bloque, sinon un plan neuf ; un repas déjà mangé ne s'efface pas : le plus fidèle dit alors ce qui bloque.
function choisir<C extends Choix>(avant: Menu | null, o: Refait<C>, verifie: (menu: Menu) => Result): Menu {
  // un par un : le premier convient presque toujours
  const sain = plansFideles(avant, o).find((x) => !bloquantes(verifie(x).errors).length)
  return sain ?? plansFideles(avant, o).find(() => entame(avant?.plats ?? [], o.debut)) ?? o.planifie(o.choix, o.personnes)
}

// Le plan d'une sélection en gardant ce que le foyer a arrangé à la main dans l'ancien ; l'aperçu et la validation passent par ici, pour montrer la même semaine.
// plan : avant de reprendre échanges et coches, ce qui bloque s'y lit
export function replanifier<C extends Choix>(avant: Menu | null, o: Refait<C>, verifie: (menu: Menu) => Result): { plan: Menu; menu: Menu } {
  const plan = choisir(avant, o, verifie)
  // l'âge des plats compté depuis la session, comme le plan lui-même, même en cours de semaine
  const erreursDe = (menu: Menu) => verifie({ ...menu, premier_repas: undefined }).errors
  const deja = erreursDe(plan)
  return { plan, menu: reprendre(avant, plan, (x) => nouvellesBloquantes(deja, erreursDe(x)).length === 0, o.debut) }
}

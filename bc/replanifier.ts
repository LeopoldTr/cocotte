import { dejaCuits, joursCuits } from "./cuits.ts"
import { entame } from "./passe.ts"
import type { Choix } from "./planning.ts"
import { remplirPlaces } from "./places-vides.ts"
import { reprendre } from "./reprise.ts"
import { plansFideles } from "./reserver.ts"
import type { Refait } from "./reserver.ts"
import { bloquantes, nouvellesBloquantes } from "./semaine.ts"
import type { Catalog, Menu, Result } from "./types.ts"

// Le premier plan fidèle que rien ne bloque, sinon un plan neuf ; un repas déjà mangé ne s'efface pas : le plus fidèle dit alors ce qui bloque.
function choisir<C extends Choix>(avant: Menu | null, o: Refait<C>, verifie: (menu: Menu) => Result): Menu {
  // l'âge des plats déjà cuisinés se lit avant de choisir : un repas arrangé où l'un d'eux ne tient plus se replanifie
  const fideles = () => plansFideles(avant, o).map((x) => dejaCuits(avant, x, o.debut))
  // un par un : le premier convient presque toujours
  const sain = fideles().find((x) => !bloquantes(verifie(x).errors).length)
  return sain ?? fideles().find(() => entame(avant?.plats ?? [], o.debut)) ?? dejaCuits(avant, o.planifie(o.choix, o.personnes), o.debut)
}

// Le plan d'une sélection en gardant ce que le foyer a arrangé à la main dans l'ancien ; l'aperçu et la validation passent par ici, pour montrer la même semaine.
export function replanifier<C extends Choix>(avant: Menu | null, neuf: Refait<C> & { catalogue: Catalog }, verifie: (menu: Menu) => Result): Menu {
  // un plat déjà cuisiné se sert selon son vrai jour, sauf un soir choisi depuis
  const cuits = joursCuits(avant, neuf.depart, neuf.debut)
  const o = { ...neuf, choix: neuf.choix.map((c) => (cuits.has(c.id) && !c.jour_cuisson ? { ...c, cuit: cuits.get(c.id) } : c)) }
  const plan = choisir(avant, o, verifie)
  // l'âge des plats compté depuis la session, comme le plan lui-même, même en cours de semaine
  const erreursDe = (menu: Menu) => verifie({ ...menu, premier_repas: undefined }).errors
  const deja = erreursDe(plan)
  const repris = reprendre(avant, plan, (x) => nouvellesBloquantes(deja, erreursDe(x)).length === 0, o.debut)
  const recette = (id: string) => o.choix.find((c) => c.id === id)
  return remplirPlaces(repris, { ...o, peut: (id, mangeurs) => !!recette(id) && o.peut(recette(id) as C, mangeurs) })
}

import { nomLibre } from "./consomme.ts"
import type { Texte } from "./messages.ts"
import { garderPasse } from "./passe.ts"
import type { Menu } from "./types.ts"

// Un plat parti laisse son nom à la même recette, cuisinée à nouveau : ses repas mangés et ses étapes restent sous un autre.
function liberer(m: Menu, id: string | undefined): Menu {
  if (!m.plats.some((p) => p.id === id && p.retire)) return m
  const libre = nomLibre(m, id as string)
  const nomme = (x: string) => (x === id ? libre : x)
  return {
    ...m,
    plats: m.plats.map((p) => ({ ...p, id: nomme(p.id) })),
    session: m.session?.map((e) => ({ ...e, pour: e.pour.map(nomme) })),
    ...(m.combles ? { combles: m.combles.map((c) => ({ ...c, plat: nomme(c.plat) })) } : {}),
  }
}

type Change = { menu: Menu; erreurs: Texte[] }
// Une modification d'un plan validé (par : la recette qu'elle y met) ; refusée, le plan ne bouge pas
export function modifier(m: Menu, debut: number, par: string | undefined, change: (m: Menu) => Change): Change {
  const libre = liberer(m, par)
  const r = change(libre)
  return r.erreurs.length ? { menu: m, erreurs: r.erreurs } : { menu: garderPasse(libre, r.menu, debut), erreurs: [] }
}

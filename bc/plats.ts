import type { Menu, Plat } from "./types.ts"

export const avecPlats = (m: Menu, plats: Plat[]) => ({ ...m, plats, params: { ...m.params, plats: plats.length, portions: plats.reduce((n, x) => n + x.portions, 0) } })

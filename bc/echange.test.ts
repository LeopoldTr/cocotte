import { test } from "node:test"
import assert from "node:assert/strict"
import { catalog, menu, plat } from "./fixtures.ts"
import { echanger } from "./echange.ts"
import type { Plat } from "./types.ts"

const ab = ["a", "b"]
// garde 3 j (fixture) : à partir de jeudi, une portion congelable part au congélateur
const A = (over: Partial<Plat> = {}) => plat({ id: "A", nom: "Dinde", portions: 4, jours: [1, 2], repas: ["midi", "soir"], parts: [2, 2], mangeurs: [ab, ab], ...over })
const B = (over: Partial<Plat> = {}) => plat({ id: "B", nom: "Dahl", portions: 4, jours: [1, 3], repas: ["soir", "midi"], parts: [2, 2], mangeurs: [ab, ab], ...over })
const ok = (r: ReturnType<typeof echanger>) => {
  assert.deepEqual(r.erreurs, [])
  return r.menu
}
const erreurs = (r: ReturnType<typeof echanger>) => r.erreurs

test("swapping two fresh meals moves their dishes, portions and eaters, nothing else", () => {
  const m = ok(echanger(menu({ plats: [A(), B()] }), { jour: 2, moment: "soir" }, { jour: 3, moment: "midi" }, catalog))
  assert.deepEqual([m.plats[0].jours, m.plats[0].repas, m.plats[0].parts], [[1, 3], ["midi", "midi"], [2, 2]])
  assert.deepEqual([m.plats[1].jours, m.plats[1].repas], [[1, 2], ["soir", "soir"]])
  assert.deepEqual(m.session, menu().session)
})

test("a swap needs the same people at both meals, and never another freezing plan", () => {
  const seul = B({ jours: [1, 3], mangeurs: [ab, ["a"]], parts: [2, 1] })
  assert.match(erreurs(echanger(menu({ plats: [A(), seul] }), { jour: 2, moment: "soir" }, { jour: 3, moment: "midi" }, catalog))[0], /pas les mêmes personnes/)
  // la dinde non congelable ne tient pas jusqu'à vendredi
  const tard = B({ jours: [1, 5], congelable: true })
  assert.match(erreurs(echanger(menu({ plats: [A(), tard] }), { jour: 2, moment: "soir" }, { jour: 5, moment: "midi" }, catalog)).join(), /ne se congèle pas/)
  // congelable des deux côtés : la portion fraîche partirait au congélateur à la place de l'autre
  const congeles = [A({ congelable: true }), tard]
  assert.match(erreurs(echanger(menu({ plats: congeles }), { jour: 2, moment: "soir" }, { jour: 5, moment: "midi" }, catalog)).join(), /congélateur/)
  // un même plat de part et d'autre : on mange d'abord les boîtes du frigo
  const meme = A({ congelable: true, jours: [2, 5], repas: ["soir", "midi"] })
  ok(echanger(menu({ plats: [meme] }), { jour: 2, moment: "soir" }, { jour: 5, moment: "midi" }, catalog))
})

test("non-covered people follow their meal", () => {
  const m = ok(
    echanger(menu({ plats: [A()], non_couverts: [{ jour: 3, moment: "soir", mangeurs: ab }] }), { jour: 2, moment: "soir" }, { jour: 3, moment: "soir" }, catalog),
  )
  assert.deepEqual(m.non_couverts, [{ jour: 2, moment: "soir", mangeurs: ab }])
  assert.deepEqual(m.plats[0].jours, [1, 3])
})

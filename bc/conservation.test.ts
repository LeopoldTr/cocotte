import { test } from "node:test"
import assert from "node:assert/strict"
import { boites } from "./conservation.ts"
import { catalog, menu, plat } from "./fixtures.ts"

test("box labels follow the session day: Saturday session, 3 days in the fridge", () => {
  const b = boites(menu({ decalage: 1, plats: [plat(), plat({ id: "b", jours: [6], congelable: true })] }), catalog)
  assert.equal(b.session, "samedi 26 septembre")
  assert.deepEqual(b.plats.map((p) => [p.frigo, p.congelateur, p.congeler]), [
    ["à consommer avant le mardi 29 septembre au soir", null, 0],
    [null, "congelé le samedi 26 septembre, à sortir la veille du jour prévu", 2],
  ])
})

test("a plan with depart dates its session the day before jour 1", () => {
  assert.equal(boites(menu({ decalage: 0, depart: 7 }), catalog).session, "samedi 26 septembre")
  assert.equal(boites(menu({ decalage: 0, depart: 3 }), catalog).session, "mardi 29 septembre")
  assert.equal(boites(menu({ decalage: 0, depart: 3, plats: [plat({ jours: [1] })] }), catalog).plats[0].frigo, "à consommer avant le vendredi 2 octobre au soir")
})

test("a dish cooked on its own day is labelled from that day (Tuesday), not from the session (Saturday)", () => {
  const m = menu({ decalage: 0, depart: 7, plats: [plat({ jour_cuisson: 3, jours: [3, 4, 7], congelable: true })] })
  assert.deepEqual(boites(m, catalog).plats.map((p) => [p.frigo, p.congelateur, p.congeler]), [
    ["à consommer avant le vendredi 2 octobre au soir", "congelé le mardi 29 septembre, à sortir la veille du jour prévu", 2 / 3],
  ])
})

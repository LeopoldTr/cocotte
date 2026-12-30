import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { creneau } from "./echange.ts"
import { catalog, data } from "./fixtures.ts"
import { servicesDe } from "./passe.ts"
import { planifier } from "./planning.ts"
import type { Choix } from "./planning.ts"
import { replanifier } from "./replanifier.ts"
import type { Mangeur, Menu } from "./types.ts"

const table: Mangeur[] = ["x", "y"].map((id) => ({ id, nom: id, part: 1, micro_ondes: true, repas: Array(14).fill("maison"), regime: "omnivore", sans_porc: false, allergenes: [], exclus: [], a_eviter: [] }))
const recette = (id: string, choisies: number, over: Partial<Choix> = {}): Choix => ({ id, nom: `Plat ${id}`, cuisine: "levantine", portions: 2, choisies, ingredients: [{ nom: "riz basmati", qte: 160, unite: "g" }], frigo_jours: 3, congelable: true, etapes: [{ texte: "Cuire le riz", min: 20 }], ...over })
const refaire = (avant: Menu | null, choix: Choix[], debut: number, peut: (c: Choix, ids: string[]) => boolean = () => true) =>
  replanifier(avant, { choix, personnes: table, depart: 1, debut, peut, catalogue: catalog, planifie: (xs, qui) => planifier({ semaine: "2026-W45", budget: 100, choix: xs, personnes: qui, debut, depart: 1, catalogue: catalog }) }, (m) => check(m, data()))
const repas = (m: Menu, id: string) => m.plats.filter((p) => p.id === id).flatMap(servicesDe).map((x) => `${creneau(x.r)} ${x.mangeurs.join("")}`)
const vides = (m: Menu) => (m.non_couverts ?? []).map((n) => `${creneau(n)} ${n.mangeurs.join("")}`)
const FRAGILE = { frigo_jours: 1, congelable: false }

// mercredi midi : les plats a et b couvrent jusqu'au jeudi soir, il reste des repas vides
const MERCREDI = 4
const SEMAINE = [recette("a", 8), recette("b", 4)]

test("a dish that keeps one day, added midweek, takes the empty meals and moves no other", () => {
  const avant = refaire(null, [recette("a", 4), recette("b", 4)], 0)
  const sans = refaire(avant, [recette("a", 4), recette("b", 4)], MERCREDI)
  const avec = refaire(avant, [recette("a", 4), recette("b", 4), recette("f", 4, FRAGILE)], MERCREDI)
  for (const id of ["a", "b"]) assert.deepEqual(repas(avec, id), repas(sans, id))
  assert.deepEqual(vides(sans).slice(0, 2), ["4 xy", "5 xy"])
  // cuisiné la veille du premier déjeuner à servir, il tient jusqu'à mercredi
  assert.deepEqual(repas(avec, "f"), ["4 xy", "5 xy"])
  assert.deepEqual(vides(avec), vides(sans).slice(2))
  assert.deepEqual(check(avec, data()).errors.filter((e) => e.code === "conservation"), [])
})

test("without an empty meal in time, the dish stays without one and nothing moves", () => {
  const avant = refaire(null, SEMAINE, 0)
  const sans = refaire(avant, SEMAINE, MERCREDI)
  const avec = refaire(avant, [...SEMAINE, recette("f", 2, FRAGILE)], MERCREDI)
  assert.deepEqual(repas(avec, "f"), [])
  for (const id of ["a", "b"]) assert.deepEqual(repas(avec, id), repas(sans, id))
})

test("an empty meal is only given to who can eat the dish", () => {
  const avant = refaire(null, [recette("a", 4), recette("b", 4)], 0)
  const m = refaire(avant, [recette("a", 4), recette("b", 4), recette("f", 4, FRAGILE)], MERCREDI, (c, ids) => c.id !== "f" || !ids.includes("y"))
  assert.deepEqual(repas(m, "f"), ["4 x", "5 x"])
  assert.deepEqual(vides(m).slice(0, 2), ["4 y", "5 y"])
})

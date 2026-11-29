// Rejoue, sur le vérificateur d'étapes de session (bc.ts: check, dans le bloc "mentionne … absent des recettes"), des
// textes d'étapes réellement écrits par le modèle lors de bancs d'essai jugés corrects (orchestree2, w41-prod). Une
// nouvelle règle qui en flaguerait un casse ce test : cf. le fil des correctifs 2f09e25, 6653352, 5ac8599, 10ce956
// (bench-findings) où chaque fix n'avait couvert que des cas écrits à la main.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { check } from "./check.ts"
import { enClair } from "./problemes.ts"
import type { Catalog, Data, Foyer, Menu, Plat, Reference } from "./types.ts"
import { loadData } from "../server/app.ts"

type Cas = { cas: string; source: string; texte: string; pour: string[]; plats: { id: string; nom: string; ingredients: Plat["ingredients"] }[] }

const cas: Cas[] = JSON.parse(readFileSync(new URL("./etapes-reelles.json", import.meta.url), "utf8"))

const racine = new URL("../", import.meta.url)
const { catalog, reference, ciqual }: { catalog: Catalog; reference: Reference; ciqual: Data["ciqual"] } = loadData(racine)

const foyer: Foyer = {
  budget_max: 1000,
  session_max_min: 1000,
  anti_repetition_semaines: 0,
  exclus: [],
  a_eviter: [],
  cuisines: ["levantine", "indienne", "américaine", "coréenne"],
}
const data: Data = { catalog, reference, ciqual, foyer, history: [] }

// un menu minimal mais valide pour le schéma : seuls le texte d'étape et les ingrédients des recettes citées comptent pour ce contrôle
const menuDe = (c: Cas): Menu => {
  const plats: Plat[] = c.plats.map((p) => ({
    id: p.id,
    nom: p.nom,
    cuisine: "levantine",
    portions: 4,
    jours: [1],
    frigo_jours: 3,
    congelable: false,
    ingredients: p.ingredients,
  }))
  return {
    semaine: "2026-W41",
    params: { portions: 4 * plats.length, plats: plats.length, budget: 1000 },
    plats,
    preparations: [],
    session: [{ texte: c.texte, min: 10, pour: c.pour }],
  }
}

for (const c of cas) {
  test(`étape réelle (${c.source}) : ${c.cas}`, () => {
    const mentions = check(menuDe(c), data).warnings.map(enClair).filter((w) => w.startsWith("[session]") && w.includes("mentionne"))
    assert.deepEqual(mentions, [], `une nouvelle règle du vérificateur d'étapes ne doit pas flaguer un texte réel du modèle (cf. bench-findings) — cas "${c.cas}" (${c.source})`)
  })
}

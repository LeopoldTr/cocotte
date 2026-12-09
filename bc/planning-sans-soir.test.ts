import { createHash } from "node:crypto"
import { test } from "node:test"
import assert from "node:assert/strict"
import { reel } from "./fixtures.ts"
import { planifier } from "./planning.ts"
import type { Choix } from "./planning.ts"
import type { Line, Mangeur } from "./types.ts"

// Sans aucun soir de cuisson, le plan reste celui d'avant les soirs, à l'octet : une empreinte de semaines variées, tirées à graine fixe.
// Valeur calculée en exécutant ce même générateur contre le planifier de origin/main (8cd5152), premier_repas retiré (ajouté par cette PR aux semaines en retard).
const EMPREINTE = "a3d832d02fbfc952ae20cf2950dced43326127567eeb32290929ef60db573940"

const l = (nom: string, qte: number, unite = "g"): Line => ({ nom, qte, unite })
const RECETTES: Pick<Choix, "nom" | "cuisine" | "ingredients">[] = [
  { nom: "Dinde riz", cuisine: "française", ingredients: [l("filet de dinde", 520), l("riz basmati", 320), l("carotte", 600)] },
  { nom: "Dahl", cuisine: "indienne", ingredients: [l("lentilles corail", 300), l("lait de coco", 400, "ml"), l("épinards frais", 300)] },
  { nom: "Saumon riz", cuisine: "japonaise", ingredients: [l("pavé de saumon", 500), l("riz basmati", 300), l("courgette", 300)] },
  { nom: "Chili", cuisine: "mexicaine", ingredients: [l("bœuf haché 5 %", 450), l("haricots rouges en conserve", 2, "piece"), l("tomate", 600)] },
  { nom: "Satay", cuisine: "thaïlandaise", ingredients: [l("blanc de poulet", 500), l("beurre de cacahuète", 100), l("riz thaï", 300)] },
  { nom: "Ratatouille", cuisine: "provençale", ingredients: [l("courgette", 400), l("aubergine", 400), l("quinoa", 300)] },
]
const REGIMES = ["omnivore", "omnivore", "vegetarien", "pescetarien"] as const

function semaines(n: number) {
  let graine = 20261209
  const rnd = () => (graine = (graine * 1103515245 + 12345) % 2147483648) / 2147483648
  const entier = (max: number) => Math.floor(rnd() * max)
  return Array.from({ length: n }, () => {
    const recettes = RECETTES.filter(() => rnd() < 0.6)
    const choix: Choix[] = (recettes.length ? recettes : RECETTES.slice(0, 2)).map((r, k) => ({
      ...r,
      id: `r${k}`,
      portions: 4,
      choisies: 2 + 2 * entier(8),
      frigo_jours: 1 + entier(4),
      congelable: rnd() < 0.5,
      froid: rnd() < 0.2,
    }))
    const personnes: Mangeur[] = Array.from({ length: 1 + entier(5) }, (_, e) => ({
      id: `p${e}`,
      nom: `P${e}`,
      regime: REGIMES[entier(REGIMES.length)],
      sans_porc: false,
      allergenes: [],
      exclus: rnd() < 0.15 ? ["riz basmati"] : [],
      a_eviter: [],
      part: rnd() < 0.3 ? 0.5 : 1,
      micro_ondes: rnd() < 0.5,
      repas: Array.from({ length: 14 }, () => [null, "emporter", "maison", "maison", "maison"][entier(5)] as Mangeur["repas"][number]),
    }))
    return { choix, personnes, depart: 1 + entier(7), debut: rnd() < 0.8 ? 0 : entier(14) }
  })
}

test("without any cooking evening, 600 varied weeks plan exactly as before", () => {
  const plans = semaines(600).map((s) => {
    const { premier_repas, ...m } = planifier({ semaine: "2026-W50", budget: 200, catalogue: reel, ...s }) as ReturnType<typeof planifier> & { premier_repas?: unknown }
    return m
  })
  assert.equal(createHash("sha256").update(JSON.stringify(plans)).digest("hex"), EMPREINTE)
})

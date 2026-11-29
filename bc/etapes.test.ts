import { test } from "node:test"
import assert from "node:assert/strict"
import { segments, structurer, structurerEtape } from "./etapes.ts"

test("a step splits into gestures on a sentence end or a semicolon, never on a decimal comma", () => {
  const { gestes } = structurer("Mercimek : cuire 400 g de lentilles corail dans 1 L d'eau (15 min / 100 °C) ; revenir 1,2 kg d'oignon. Ajouter 2 cs d'huile.")
  assert.deepEqual(gestes, [
    [{ texte: "Mercimek : cuire " }, { qte: 400, unite: "g" }, { texte: " de lentilles corail dans " }, { valeur: 1, unite: "L" }, { texte: " d'eau (" }, { valeur: 15, unite: "min" }, { texte: " / " }, { valeur: 100, unite: "°C" }, { texte: ")" }],
    [{ texte: "revenir " }, { qte: 1.2, unite: "kg" }, { texte: " d'oignon." }],
    [{ texte: "Ajouter " }, { qte: 2, unite: "cs" }, { texte: " d'huile." }],
  ])
})

test("quantities become tokens: thousands, spelled-out spoons, temperatures and percentages", () => {
  assert.deepEqual(segments("Tailler 1 200 g de bœuf"), [{ texte: "Tailler " }, { qte: 1200, unite: "g" }, { texte: " de bœuf" }])
  assert.deepEqual(segments("Verser 2 c. à soupe d'huile et 0,5 cc de sel"), [{ texte: "Verser " }, { qte: 2, unite: "cs" }, { texte: " d'huile et " }, { qte: 0.5, unite: "cc" }, { texte: " de sel" }])
  assert.deepEqual(segments("1 000 ml d'eau à 200°C, crème à 30 %, 25 cl de lait"), [
    { qte: 1000, unite: "ml" },
    { texte: " d'eau à " },
    { valeur: 200, unite: "°C" },
    { texte: ", crème à " },
    { valeur: 30, unite: "%" },
    { texte: ", " },
    { qte: 25, unite: "cl" },
    { texte: " de lait" },
  ])
  // un mot qui commence par une unité n'en est pas une, un nombre seul reste du texte
  assert.deepEqual(segments("2 gousses, 3 carottes"), [{ texte: "2 gousses, 3 carottes" }])
})

test("timers are the written durations, else the unattended time of the step", () => {
  assert.deepEqual(structurer("Cuire 12 minutes puis 1 minute à feu vif. Reposer 12 min.").minuteurs, [
    { min: 12 },
    { min: 1 },
  ])
  assert.deepEqual(structurer("Cuire jusqu'à ce que ce soit tendre.", 25).minuteurs, [{ min: 25 }])
  assert.deepEqual(structurer("Éplucher les oignons.", 0).minuteurs, [])
  assert.deepEqual(structurer("Mijoter 20 min.", 25).minuteurs, [{ min: 20 }])
})

test("a structured step keeps its fields and re-derives the same structure", () => {
  const e = structurerEtape({ texte: "Mijoter 20 min.", min: 25 })
  assert.equal(e.min, 25)
  assert.deepEqual(structurerEtape(e), e)
})

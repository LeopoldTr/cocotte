import { test } from "node:test"
import assert from "node:assert/strict"
import { cuissonsAuMicroOndes } from "./cuisson.ts"

const etapes = (...t: string[]) => ({ etapes: t.map((texte) => ({ texte })) })

test("a step that cooks in the microwave is refused, melting, thawing or a microwave-safe box is not", () => {
  // relevées dans les recettes générées pour le foyer Martin (17/10 au 7/11)
  assert.equal(cuissonsAuMicroOndes(etapes("Cuire le récipient de pommes de terre au micro-ondes pendant 16 minutes à 900 W.")).length, 1)
  assert.equal(cuissonsAuMicroOndes(etapes("Mettre les 700 g de dés de courge et 60 ml d'eau dans un saladier micro-ondable de 2,5 litres. Couvrir et cuire 12 minutes à 800 W.")).length, 1)
  assert.deepEqual(
    cuissonsAuMicroOndes(
      etapes(
        "Faire fondre 40 g de beurre dans un bol au micro-ondes pendant 40 secondes à 600 W.",
        "Répartir le riz et les aubergines cuits entre 4 boîtes peu profondes adaptées au micro-ondes.",
        "Cuire les pommes de terre 25 minutes dans une casserole d'eau salée frémissante.",
      ),
    ),
    [],
  )
})

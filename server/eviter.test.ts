import { test } from "node:test"
import assert from "node:assert/strict"
import { auCatalogue, call, newFoyer, recette } from "./fixtures.ts"

test("a vegetable someone would rather avoid is said on every recipe that has it, and proposed only when nothing else fits", async () => {
  const legumes = ["aubergine", "courgette", "carotte", "poivron rouge", "brocoli"]
  const cuisines = ["levantine", "turque", "grecque", "indienne", "persane"]
  for (const [i, legume] of legumes.entries())
    await auCatalogue(recette(`Pois chiches et ${legume}`, cuisines[i], { ingredients: [{ nom: "pois chiches", qte: 400, unite: "g" }, { nom: legume, qte: 500, unite: "g" }, { nom: "huile d'olive", qte: 2, unite: "cs" }] }))
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { preferences: { a_eviter: ["courgettes", "aubergine"] } }, f.jeton)

  const recettes = (await call("GET", "/recettes", undefined, f.jeton)).body
  assert.deepEqual(
    recettes.filter((r: any) => r.a_eviter.length).map((r: any) => [r.nom, r.a_eviter]),
    [["Pois chiches et aubergine", ["Alex préfère éviter aubergine : aubergine"]], ["Pois chiches et courgette", ["Alex préfère éviter courgettes : courgette"]]],
  )
  const choisies = (await call("POST", "/semaines/2026-W45/proposer", {}, f.jeton)).body.propositions.filter((p: any) => p.portions > 0)
  assert.ok(choisies.length > 0)
  assert.deepEqual(choisies.flatMap((p: any) => p.alertes), [])
})

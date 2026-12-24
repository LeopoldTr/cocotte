import { test } from "node:test"
import assert from "node:assert/strict"
import { allergiesDuFoyer } from "./allergies.ts"
import { ALLERGENES } from "./types.ts"
import type { Allergene, Catalog, Item, Personne } from "./types.ts"

const item = (allergenes: Allergene[]): Item => ({ prix: 3, unite: "g", rayon: "Épicerie", cat: "condiment", ciqual: null, allergenes }) as unknown as Item
const cat: Catalog = { "beurre de cacahuète": item(["arachides"]), riz: item([]) }
const qui = (nom: string, allergenes: Allergene[]): Personne => ({ nom, regime: "omnivore", sans_porc: false, allergenes, exclus: [], a_eviter: [] })
const recette = (id: string, nom: string, article: string, texte = "Cuire.") => ({ id, nom, ingredients: [{ nom: article, qte: 100, unite: "g" as const }], etapes: [{ texte }] })
const riz = recette("r1", "Riz nature", "riz")

test("allergiesDuFoyer : rien trouvé, la phrase dit ce qui a été lu, jamais « sans »", () => {
  assert.deepEqual(allergiesDuFoyer([riz], [qui("Lina", ["arachides"]), qui("Léo", [])], cat, "fr"), [
    { ok: true, plat: null, titre: "Lina est allergique aux arachides", detail: "Aucune arachide dans les ingrédients." },
  ])
  assert.deepEqual(allergiesDuFoyer([riz], [qui("Lina", ["arachides"])], cat, "en"), [{ ok: true, plat: null, titre: "Lina is allergic to peanuts", detail: "No peanuts in the ingredients." }])
  for (const x of allergiesDuFoyer([riz], [qui("Lina", [...ALLERGENES])], cat, "fr")) assert.match(x.detail, /^Aucune? .* dans les ingrédients\.$/)
})

test("allergiesDuFoyer : chaque plat en cause est nommé, avec l'ingrédient ou le mot et sa place", () => {
  const nouilles = recette("r2", "Nouilles sautées", "beurre de cacahuète")
  const salade = recette("r3", "Salade", "riz", "Parsemer de cacahuètes.")
  assert.deepEqual(allergiesDuFoyer([riz, nouilles, salade], [qui("Lina", ["arachides"])], cat, "fr"), [
    { ok: false, plat: "r2", titre: "Lina est allergique aux arachides", detail: "« Nouilles sautées » contient : beurre de cacahuète." },
    { ok: false, plat: "r3", titre: "Lina est allergique aux arachides", detail: "« Salade » nomme « cacahuètes » à l'étape 1." },
  ])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { annulations } from "./allergenes-annule.ts"
import { allergenesDesTextes } from "./allergenes-texte.ts"
import type { RecetteLue } from "./allergenes-texte.ts"
import { check } from "./check.ts"
import { avec, menu, personne, plat, reel } from "./fixtures.ts"
import { alertesT } from "./regimes.ts"

const NOM = "Pâtes sans gluten à la bolognaise"
const lue = (r: Partial<RecetteLue>): RecetteLue => ({ nom: NOM, ingredients: [], ...r })
const etapes = (...textes: string[]) => ({ etapes: textes.map((texte) => ({ texte })) })
// chaque mot bloqué, et les phrases que le message montre
const cites = (r: Partial<RecetteLue>) => Object.fromEntries(allergenesDesTextes(lue(r), reel).filter((x) => ["gluten", "arachides", "lait"].includes(x.allergene)).map((x) => [x.mot, annulations(lue(r), x, reel).map((a) => `${a.phrase} | ${a.ou.fr}`)]))

test("the sentence that cancels « sans » is quoted as written, with its place, wherever it stands", () => {
  const enfants = (ou: string) => ({ Pâtes: [`Parfait pour les enfants | ${ou}`], gluten: [`Parfait pour les enfants | ${ou}`] })
  assert.deepEqual(cites({ description: "Un plat de dimanche. Parfait pour les enfants." }), enfants("dans la description"))
  assert.deepEqual(cites({ jour_j: "Parfait pour les enfants" }), enfants("dans le jour J"))
  assert.deepEqual(cites({ rangement: "Parfait pour les enfants" }), enfants("dans le rangement"))
  assert.deepEqual(cites(etapes("Cuire le riz", "Parfait pour les enfants")), enfants("à l'étape 2"))
  assert.deepEqual(cites({ nom: "Nouilles sautées sans cacahuètes", jour_j: "Pour Léo, en ajouter au moment de servir" }), { Nouilles: [], cacahuètes: ["Pour Léo, en ajouter au moment de servir | dans le jour J"] })
})

test("every sentence to fix is quoted at once", () => {
  assert.deepEqual(cites({ description: "Parfait pour les enfants", rangement: "Congeler les autres parts" }).gluten, ["Parfait pour les enfants | dans la description", "Congeler les autres parts | dans le rangement"])
})

test("a sentence with an unknown word, or one that takes the food up again, is quoted too", () => {
  assert.deepEqual(cites({ nom: "Poulet", description: "Un vrai délice sans gluten" }), { gluten: ["Un vrai délice sans gluten | dans la description"] })
  assert.deepEqual(cites({ nom: "Poulet", jour_j: "Cuire sans beurre" }), { beurre: ["Cuire sans beurre | dans le jour J"] })
  assert.deepEqual(cites(etapes("Cuire les pâtes 10 min puis égoutter. Servir.")), { pâtes: ["Cuire les pâtes 10 min puis égoutter | à l'étape 1"] })
})

test("a food that is really named keeps its own message, whatever another sentence says", () => {
  assert.deepEqual(cites({ nom: "Poulet", description: "Parfait pour les enfants", jour_j: "Parsemer de cacahuètes" }), { cacahuètes: [] })
  assert.deepEqual(cites({ nom: "Riz sans cacahuètes", description: "Parfait pour les enfants", jour_j: "Parsemer de cacahuètes" }), { cacahuètes: [] })
})

test("the message says the word, the sentence, its place and what to do, in both languages", () => {
  const lina = avec(personne("Lina", { allergenes: ["gluten"] }))
  const messages = (over: object) => check(menu({ plats: [plat({ nom: "Dinde", ...over })] }), lina).errors.filter((e) => e.code === "allergene").map((e) => e.textes)
  assert.deepEqual(messages({ description: "Sans gluten. Parfait pour les enfants" }), [
    {
      fr: "gluten : « gluten » dans la description (Dinde) — Lina. La recette dit « sans », mais ce n'est pas cru à cause de « Parfait pour les enfants » dans la description. Si personne n'a cet aliment dans son assiette, enlève ou reformule cette phrase ; sinon, écarte cette recette",
      en: "gluten: “gluten” in the description (Dinde) — Lina. The recipe says “without”, but that is not trusted because of “Parfait pour les enfants” in the description. If nobody has this food on their plate, remove or reword this sentence; otherwise, leave this recipe out",
    },
  ])
  const [deux] = messages({ description: "Sans gluten. Parfait pour les enfants", rangement: "Congeler les autres parts" })
  assert.match(deux.fr, /« Parfait pour les enfants » dans la description et de « Congeler les autres parts » dans le rangement\. .* ces phrases ;/)
  assert.match(deux.en, /“Parfait pour les enfants” in the description and “Congeler les autres parts” in the storage notes\. .* these sentences;/)
  assert.deepEqual(alertesT(lue({ nom: "Dinde", description: "Sans gluten. Parfait pour les enfants" }), [personne("Lina", { allergenes: ["gluten"] })], reel), [
    {
      fr: "allergie de Lina : gluten (« gluten » dans la description, son « sans » n'est pas cru à cause de « Parfait pour les enfants » dans la description)",
      en: "Lina's allergy: gluten (“gluten” in the description, its “without” is not trusted because of “Parfait pour les enfants” in the description)",
    },
  ])
})

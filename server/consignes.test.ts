import { t } from "../bc/messages.ts"
import { test } from "node:test"
import assert from "node:assert/strict"
import type { Mangeur } from "../bc/types.ts"
import { besoinsPrompt, retours } from "./consignes.ts"
import { alerte, erreur } from "../bc/problemes.ts"
import type { Code } from "../bc/problemes.ts"
import { repas } from "./fixtures.ts"

// « [code] texte » relu en problème : le texte renvoyé au modèle doit en ressortir à l'identique
const lu = (f: typeof erreur) => (s: string) => f(s.slice(1, s.indexOf("]")) as Code, t(s.slice(s.indexOf("]") + 2), ""))

test("the check's findings keep the hard problems and a meal with nothing planned, and leave out nutrition, leftovers, conservation, session length and a repeated cuisine", () => {
  const courses = [10, 30, 5, 20, 1, 25].map((cout, i) => ({ rayon: "x", nom: `article ${i}`, besoin: "", achat: "", surplus: false, cout, verifier: [], recettes: [] }))
  const r = retours({
    errors: [
      lu(erreur)("[session] 300 min > 120 min"),
      lu(erreur)("[session] 60.5 min > 60 min"),
      lu(erreur)("[budget] 112,00 € > 100,00 €"),
      lu(erreur)("[portions] Dinde : proteine 0,50 portion/pers (min 0,7)"),
      lu(erreur)("[conservation] Dinde : mangé au jour 5 mais ne tient que 3 j et n'est pas congelable"),
    ],
    warnings: [
      lu(alerte)("[nutrition] Dinde : sel 3,2 g (max 2.5) par portion"),
      lu(alerte)("[reste] riz : 700 g en trop (1,35 €), vendu par 1000 g"),
      lu(alerte)("[portions] Dinde : pas de feculent"),
      lu(alerte)("[session] étape 2 mentionne carotte, absent des recettes de l'étape"),
      lu(alerte)("[à éviter] saumon (Dinde)"),
      lu(alerte)("[structure] cuisine hors rotation : bretonne (Dinde)"),
      lu(alerte)("[variété] cuisine en double : levantine"),
      lu(alerte)("[repas] vendredi soir : rien de prévu pour Anne"),
    ],
    courses,
  })
  assert.deepEqual(r, [
    "[budget] 112,00 € > 100,00 € ; postes les plus chers : article 1 30,00 €, article 5 25,00 €, article 3 20,00 €, article 0 10,00 €, article 2 5,00 €",
    "[portions] Dinde : proteine 0,50 portion/pers (min 0,7)",
    "[session] étape 2 mentionne carotte, absent des recettes de l'étape",
    "[à éviter] saumon (Dinde)",
    "[structure] cuisine hors rotation : bretonne (Dinde)",
    "[repas] vendredi soir : rien de prévu pour Anne",
  ])
})

test("the prompt counts the meals left in a plan that starts on Wednesday, still naming the real weekdays", () => {
  // du lundi au vendredi ; session mardi, mercredi midi passé
  const anne: Mangeur = { id: "a", nom: "Anne", regime: "omnivore", sans_porc: false, allergenes: [], exclus: [], a_eviter: [], part: 1, micro_ondes: true, repas: repas(10) as Mangeur["repas"] }
  const lignes = besoinsPrompt([anne], 1, 3)
  assert.deepEqual([lignes[0], lignes.at(-1)], ["Repas à couvrir : 9", "- Anne : midi lundi, mardi, jeudi, vendredi ; soir du lundi au vendredi"])
})

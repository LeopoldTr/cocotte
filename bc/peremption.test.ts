import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { catalog, menu, plat, reel, reference, roast } from "./fixtures.ts"
import { achatParDefaut, conservationDesCourses, cuissonsDesArticles, derniereCuisson, fraicheur, gardeAchat, peremptionCourte, plageDesDates } from "./peremption.ts"
import { RAYONS } from "./types.ts"
import type { Item, Reference } from "./types.ts"

const ref: Reference = JSON.parse(readFileSync(new URL("../data/reference.json", import.meta.url), "utf8"))

test("every catalogue item, a learned one included, resolves a positive shelf life after purchase", () => {
  assert.deepEqual(RAYONS.filter((r) => !(ref.garde_achat[r] > 0)), [])
  assert.deepEqual(Object.entries(reel).filter(([, it]) => !(gardeAchat(it, ref) > 0)).map(([k]) => k), [])
  const appris: Item = { cat: "condiment", unite: "ml", prix: 5, rayon: "Épicerie du monde", appris: true }
  assert.equal(gardeAchat(appris, ref), 180)
  assert.equal(gardeAchat({ ...appris, rayon: "Jardinerie" }, ref), 1)
})

test("dry goods and cans keep for months, butter and hard cheese for weeks, eggs and dairy of unknown kind prudently less, meat, fish, salad and herbs a few days", () => {
  const jours = (nom: string) => gardeAchat(reel[nom], ref)
  assert.deepEqual(["lentilles vertes", "pâtes courtes", "tomates pelées en conserve", "petits pois surgelés"].filter((nom) => jours(nom) < 60), [])
  assert.deepEqual(["beurre doux", "comté", "lait demi-écrémé", "tortilla de blé"].map(jours), [30, 30, 30, 45])
  assert.deepEqual(["œuf", "crème liquide", "saumon fumé", "jambon cru", "lardon fumé"].map(jours), [10, 14, 7, 10, 10])
  assert.deepEqual(["bœuf haché 15 %", "blanc de poulet", "pavé de saumon", "laitue", "basilic", "persil plat"].filter((nom) => jours(nom) > 3), [])
})

// courses le 12/12, session le samedi 26/12, repas du dimanche 27/12 (jour 1) au vendredi 1er janvier
const fetes = menu({
  semaine: "2026-W53",
  depart: 7,
  plats: [
    plat({ id: "a", jours: [1, 6], ingredients: [{ nom: "lentilles vertes", qte: 300, unite: "g" }, { nom: "bœuf haché 15 %", qte: 400, unite: "g" }] }),
    plat({
      id: "b",
      jours: [3],
      ingredients: [{ nom: "pavé de saumon", qte: 300, unite: "g" }, { nom: "crème liquide", qte: 200, unite: "ml" }, { nom: "persil plat", qte: 10, unite: "g" }],
      jour_j: "Parsemer de persil plat au moment de servir.",
    }),
  ],
  session: [
    { texte: "Cuire les lentilles et saisir le bœuf haché.", min: 30, pour: ["a"] },
    { texte: "Cuire le saumon dans la crème.", min: 20, pour: ["b"] },
  ],
})

test("an article is used raw the day its dish is cooked, the session for now; one added on the day keeps its meal's date", () => {
  const c = cuissonsDesArticles(fetes, reel, ref)
  assert.deepEqual(c.get("lentilles vertes"), { premiere: "2026-12-26", derniere: "2026-12-26" })
  assert.deepEqual(c.get("pavé de saumon"), { premiere: "2026-12-26", derniere: "2026-12-26" })
  assert.deepEqual(c.get("persil plat"), { premiere: "2026-12-29", derniere: "2026-12-29" })
  // le jour J ne nomme rien que la session cuise déjà ; sans session, tout est cuisiné à la session
  assert.equal(cuissonsDesArticles({ ...fetes, session: [] }, reel, ref).get("persil plat")?.premiere, "2026-12-26")
  const prepa = cuissonsDesArticles(menu({ plats: [plat({ jours: [2] })], preparations: [roast({ a: 1 })] }), catalog, reference)
  assert.deepEqual(prepa.get("aubergine"), { premiere: "2026-09-27", derniere: "2026-09-27" })
  // un ancien plan sans depart commence lundi, sa session la veille
  assert.deepEqual(cuissonsDesArticles(menu(), catalog, reference).get("riz basmati"), { premiere: "2026-09-27", derniere: "2026-09-27" })
  assert.equal(derniereCuisson(fetes), "2026-12-26")
})

test("shopping on 12/12 for a session on 26/12: dry goods and cream now, minced beef and salmon from the day before the session", () => {
  const lignes = conservationDesCourses(["lentilles vertes", "bœuf haché 15 %", "pavé de saumon", "crème liquide", "persil plat", "inconnu"].map((nom) => ({ nom })), {
    cuissons: cuissonsDesArticles(fetes, reel, ref),
    cat: reel,
    ref,
    achat: "2026-12-12",
  })
  assert.deepEqual(
    lignes.map((l) => [l.nom, l.se_garde, l.acheter_des, l.perissable]),
    [
      ["lentilles vertes", true, "2026-06-29", false],
      ["bœuf haché 15 %", false, "2026-12-25", true],
      ["pavé de saumon", false, "2026-12-25", true],
      ["crème liquide", true, "2026-12-12", true],
      ["persil plat", false, "2026-12-26", true],
      ["inconnu", true, null, false],
    ],
  )
  assert.deepEqual(fraicheur("2026-12-25", { premiere: "2026-12-26", derniere: "2026-12-26" }, 1), { se_garde: true, acheter_des: "2026-12-25", deux_achats: null })
  assert.equal(conservationDesCourses([{ nom: "riz basmati" }], { cuissons: new Map(), cat: catalog, ref: reference, achat: "2026-12-11" })[0].garde_jours, 180)
})

test("a use-by date is too short only when it falls before the last day the article is cooked, not before a frozen dish's meal", () => {
  const boeuf = cuissonsDesArticles(fetes, reel, ref).get("bœuf haché 15 %")
  assert.equal(peremptionCourte("2026-12-29", boeuf), false)
  assert.equal(peremptionCourte("2026-12-26", boeuf), false)
  assert.equal(peremptionCourte("2026-12-25", boeuf), true)
  assert.equal(peremptionCourte("2026-12-25", undefined), false)
})

test("without a chosen date, shopping is on the household's usual day up to the session, else today", () => {
  // session le samedi 26/12
  assert.equal(achatParDefaut(fetes, 6, "2026-12-09"), "2026-12-26")
  assert.equal(achatParDefaut(fetes, 3, "2026-12-09"), "2026-12-23")
  assert.equal(achatParDefaut(fetes, 7, "2026-12-09"), "2026-12-20")
  assert.equal(achatParDefaut(fetes, null, "2026-12-09"), "2026-12-09")
  assert.equal(achatParDefaut(null, 3, "2026-12-09"), "2026-12-09")
  assert.deepEqual(plageDesDates("2026-12-09"), { min: "2025-12-09", max: "2029-12-08" })
})

test("one purchase must keep until the last cooking; cookings further apart than the keeping need two purchases", () => {
  // la tomate du séjour, 5 j de garde, cuisinée les 27 et 31 décembre : un seul achat, dès le 26
  assert.deepEqual(fraicheur("2026-12-12", { premiere: "2026-12-27", derniere: "2026-12-31" }, 5), { se_garde: false, acheter_des: "2026-12-26", deux_achats: null })
  // cuisinée les 21 et 31 : acheté le 26 il manquerait le 21, acheté le 16 il ne tiendrait pas le 31
  assert.deepEqual(fraicheur("2026-12-12", { premiere: "2026-12-21", derniere: "2026-12-31" }, 5), { se_garde: false, acheter_des: "2026-12-26", deux_achats: ["2026-12-16", "2026-12-26"] })
})

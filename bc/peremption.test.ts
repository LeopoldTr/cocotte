import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { catalog, menu, plat, reel, reference, roast } from "./fixtures.ts"
import { conservationDesCourses, fraicheur, gardeAchat, peremptionCourte, repasDesArticles } from "./peremption.ts"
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

// achat le 11/12, repas du dimanche 27/12 (jour 1) au vendredi 1er janvier
const fetes = menu({
  semaine: "2026-W53",
  depart: 7,
  plats: [
    plat({ id: "a", jours: [1, 6], ingredients: [{ nom: "lentilles vertes", qte: 300, unite: "g" }, { nom: "bœuf haché 15 %", qte: 400, unite: "g" }] }),
    plat({ id: "b", jours: [3], ingredients: [{ nom: "pavé de saumon", qte: 300, unite: "g" }, { nom: "lentilles vertes", qte: 100, unite: "g" }] }),
  ],
})

test("each article knows its first and last meal, through shared preparations too", () => {
  const repas = repasDesArticles(fetes, reel)
  assert.deepEqual(repas.get("lentilles vertes"), { premier: "2026-12-27", dernier: "2027-01-01" })
  assert.deepEqual(repas.get("pavé de saumon"), { premier: "2026-12-29", dernier: "2026-12-29" })
  const prepa = repasDesArticles(menu({ plats: [plat({ jours: [2] })], preparations: [roast({ a: 1 })] }), catalog)
  assert.deepEqual(prepa.get("aubergine"), { premier: "2026-09-29", dernier: "2026-09-29" })
  // un ancien plan sans depart commence lundi
  assert.deepEqual(repasDesArticles(menu(), catalog).get("riz basmati"), { premier: "2026-09-28", dernier: "2026-09-28" })
})

test("shopping two weeks ahead: what keeps can be bought now, the rest from its earliest date", () => {
  const lignes = conservationDesCourses([{ nom: "lentilles vertes" }, { nom: "bœuf haché 15 %" }, { nom: "pavé de saumon" }, { nom: "inconnu" }], {
    repas: repasDesArticles(fetes, reel),
    cat: reel,
    ref,
    achat: "2026-12-11",
  })
  assert.deepEqual(
    lignes.map((l) => [l.nom, l.se_garde, l.acheter_des, l.perissable]),
    [
      ["lentilles vertes", true, "2026-06-30", false],
      ["bœuf haché 15 %", false, "2026-12-26", true],
      ["pavé de saumon", false, "2026-12-28", true],
      ["inconnu", true, null, false],
    ],
  )
  assert.deepEqual(fraicheur("2026-12-26", "2026-12-27", 1), { se_garde: true, acheter_des: "2026-12-26" })
  assert.equal(conservationDesCourses([{ nom: "riz basmati" }], { repas: new Map(), cat: catalog, ref: reference, achat: "2026-12-11" })[0].garde_jours, 180)
})

test("a use-by date read on the pack is too short when it falls before the last meal", () => {
  const repas = { premier: "2026-12-27", dernier: "2027-01-01" }
  assert.equal(peremptionCourte("2026-12-31", repas), true)
  assert.equal(peremptionCourte("2027-01-01", repas), false)
  assert.equal(peremptionCourte("2026-12-31", undefined), false)
})

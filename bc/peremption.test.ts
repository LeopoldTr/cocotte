import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { catalog, menu, plat, reel, reference, roast } from "./fixtures.ts"
import { achatParDefaut, conservationDesCourses, cuissonsDesArticles, cuissons, derniereCuisson, fenetres, fraicheur, gardeAchat, peremptionCourte, plageDesDates } from "./peremption.ts"
import type { Cuissons } from "./peremption.ts"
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
  const jours = (x: Cuissons | undefined) => x && [x.premiere, x.derniere]
  assert.deepEqual(jours(c.get("lentilles vertes")), ["2026-12-26", "2026-12-26"])
  assert.deepEqual(jours(c.get("pavé de saumon")), ["2026-12-26", "2026-12-26"])
  assert.deepEqual(jours(c.get("persil plat")), ["2026-12-29", "2026-12-29"])
  // le jour J ne nomme rien que la session cuise déjà ; sans session, tout est cuisiné à la session
  assert.equal(cuissonsDesArticles({ ...fetes, session: [] }, reel, ref).get("persil plat")?.premiere, "2026-12-26")
  const prepa = cuissonsDesArticles(menu({ plats: [plat({ jours: [2] })], preparations: [roast({ a: 1 })] }), catalog, reference)
  assert.deepEqual(jours(prepa.get("aubergine")), ["2026-09-27", "2026-09-27"])
  // un ancien plan sans depart commence lundi, sa session la veille
  assert.deepEqual(jours(cuissonsDesArticles(menu(), catalog, reference).get("riz basmati")), ["2026-09-27", "2026-09-27"])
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
  assert.deepEqual(fraicheur("2026-12-25", { premiere: "2026-12-26", achats: ["2026-12-25"] }), { se_garde: true, acheter_des: "2026-12-25", achats: ["2026-12-25"], cuisson_avant_courses: null })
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

// les achats qu'il faut pour des jours de cuisson et une garde, achetés le 12/12
const achats = (dates: string[], garde: number, achat = "2026-12-12") => fraicheur(achat, cuissons(dates, garde))

test("one purchase must keep until the last cooking it serves; cookings further apart than the keeping are grouped into several purchases", () => {
  // la tomate du séjour, 5 j de garde, cuisinée les 27 et 31 décembre : un seul achat, dès le 26
  assert.deepEqual(achats(["2026-12-27", "2026-12-31"], 5), { se_garde: false, acheter_des: "2026-12-26", achats: ["2026-12-26"], cuisson_avant_courses: null })
  // écart égal à la garde : un seul achat ; un jour de plus : deux
  assert.deepEqual(fenetres(["2026-12-27", "2027-01-01"], 5), [["2026-12-27", "2027-01-01"]])
  assert.deepEqual(achats(["2026-12-27", "2027-01-02"], 5).achats, ["2026-12-22", "2026-12-28"])
  // le bœuf haché, 1 j de garde, cuisiné les 27, 29 et 31 : trois achats, chacun la veille
  assert.deepEqual(achats(["2026-12-27", "2026-12-29", "2026-12-31"], 1), { se_garde: false, acheter_des: "2026-12-26", achats: ["2026-12-26", "2026-12-28", "2026-12-30"], cuisson_avant_courses: null })
  // les fenêtres se ferment au plus tard : 27, 28, 30 et 1 j de garde font 27-28 puis 30
  assert.deepEqual(fenetres(["2026-12-27", "2026-12-28", "2026-12-30"], 1), [["2026-12-27", "2026-12-28"], ["2026-12-30"]])
})

test("once the shopping date has passed, what is still missing is bought now, not from a date already gone", () => {
  const dinde = cuissons(["2026-12-29"], 2), deuxFois = cuissons(["2026-12-27", "2026-12-31"], 2)
  // courses prévues le 21, dinde dès le 27
  assert.deepEqual(["2026-12-21", "2026-12-26", "2026-12-27", "2026-12-29"].map((j) => fraicheur("2026-12-21", dinde, j).se_garde), [false, false, true, true])
  // deux achats, dès le 25 puis le 29 : il en reste un à faire jusqu'au 29
  assert.deepEqual(["2026-12-26", "2026-12-29"].map((j) => fraicheur("2026-12-21", deuxFois, j).se_garde), [false, true])
  // et le premier, déjà en retard, se dit pour aujourd'hui
  assert.deepEqual(fraicheur("2026-12-21", deuxFois, "2026-12-26").achats, ["2026-12-26", "2026-12-29"])
  assert.equal(fraicheur("2026-12-21", deuxFois, "2026-12-26").acheter_des, "2026-12-26")
  // des courses encore à venir ne changent pas
  assert.equal(fraicheur("2026-12-26", dinde, "2026-12-20").se_garde, false)
})

test("shopping after one of an item's cookings is accepted but flagged, never counted as keeping", () => {
  // courses le 29 en plein séjour : la tomate du chili du 27 est déjà cuisinée
  assert.deepEqual(achats(["2026-12-27", "2026-12-31"], 5, "2026-12-29"), { se_garde: false, acheter_des: "2026-12-26", achats: ["2026-12-26"], cuisson_avant_courses: "2026-12-27" })
  assert.equal(achats(["2026-12-29", "2026-12-31"], 5, "2026-12-29").cuisson_avant_courses, null)
})

test("an item added on the day and served over several days of a session week is bought for its last meal", () => {
  // le basilic (2 j de garde) d'un jour J servi du 14 au 16 : dès le 14, plus le 12 comme sur main ; des courses le 12 ne le gardent pas
  const basilic = cuissons(["2026-12-14", "2026-12-15", "2026-12-16"], 2)
  assert.deepEqual([basilic.achats, fraicheur("2026-12-12", basilic).se_garde], [["2026-12-14"], false])
})

test("with several purchases and no shopping date, a use-by date is too short only before the end of the first purchase's cookings", () => {
  const boeuf = cuissons(["2026-12-27", "2026-12-29", "2026-12-31"], 1)
  assert.deepEqual([peremptionCourte("2026-12-26", boeuf), peremptionCourte("2026-12-27", boeuf), peremptionCourte("2026-12-30", boeuf)], [true, false, false])
})

test("with several purchases, a use-by date must reach the end of the purchase the shopping date serves", () => {
  // le bœuf haché (1 j) cuisiné les 7, 9 et 11 décembre : achats les 6, 8 et 10
  const boeuf = cuissons(["2026-12-07", "2026-12-09", "2026-12-11"], 1)
  assert.deepEqual([boeuf.achats, boeuf.fins], [["2026-12-06", "2026-12-08", "2026-12-10"], ["2026-12-07", "2026-12-09", "2026-12-11"]])
  // courses le 8 : ce bœuf sert la cuisson du 9, périmé le 8 il ne tient pas
  assert.deepEqual([peremptionCourte("2026-12-08", boeuf, "2026-12-08"), peremptionCourte("2026-12-09", boeuf, "2026-12-08")], [true, false])
  // courses avant la première cuisson : le premier achat seulement, pas de fausse alerte
  assert.deepEqual([peremptionCourte("2026-12-07", boeuf, "2026-12-05"), peremptionCourte("2026-12-06", boeuf, "2026-12-05")], [false, true])
  assert.equal(conservationDesCourses([{ nom: "bœuf haché 15 %" }], { cuissons: new Map([["bœuf haché 15 %", boeuf]]), cat: catalog, ref: reference, achat: "2026-12-08" })[0].limite_peremption, "2026-12-09")
})

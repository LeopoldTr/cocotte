import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { newFoyer, rawDb, recette } from "./fixtures.ts"

// l'heure avance dans ces tests : une API à horloge réglable sur la même base
let heure = "2026-09-01T08:00:00Z"
let appli: ReturnType<typeof createApp> | undefined
const api = () => (appli ??= createApp({ now: () => new Date(heure), db: rawDb, data: loadData(new URL("..", import.meta.url)) }))
const call = async (method: string, path: string, body?: unknown, jeton?: string) => {
  const r = await api().request(path, { method, headers: { "content-type": "application/json", ...(jeton ? { authorization: `Bearer ${jeton}` } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) })
  return { status: r.status, body: r.status === 204 ? null : ((await r.json()) as any) }
}
const midi = (jour: string) => ({ jour, moment: "midi" })
const soir = (jour: string) => ({ jour, moment: "soir" })
const TOUS = Array(14).fill("maison")

// Alex et Sam ont un téléphone, Lina (enfant, allergique aux arachides) non ; tous mangent aux 14 repas
async function maison() {
  heure = "2026-09-01T08:00:00Z"
  const f = await newFoyer("Maison", "Alex")
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: TOUS } }, f.jeton)
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  await call("PUT", `/membres/${sam.membre.id}`, { profil: { repas: TOUS } }, sam.jeton)
  const lina = (await call("POST", "/membres", { nom: "Lina", profil: { part: 0.5, allergenes: ["arachides"], repas: TOUS }, preferences: { exclus: ["coriandre"] } }, f.jeton)).body
  return { f, sam, lina }
}
// du mercredi 7 au soir au vendredi 9 octobre midi, dans la semaine 2026-W41
const DATES = { debut: soir("2026-10-07"), fin: midi("2026-10-09") }
const prevoir = async (jeton: string, over: object = {}) => call("POST", "/moi/sejours", { nom: "Le chalet", ...DATES, ...over }, jeton)
const moi = async (jeton: string) => (await call("GET", "/moi", undefined, jeton)).body
const fiche = async (jeton: string, nom: string) => (await moi(jeton)).membres.find((m: any) => m.nom === nom)
const semaine = async (jeton: string, s = "2026-W41") => (await call("GET", `/semaines/${s}`, undefined, jeton)).body
const valider = async (jeton: string, portions: number, s = "2026-W41") => {
  await semaine(jeton, s)
  for (const nom of ["Dinde A", "Dinde B"]) {
    const r = (await call("POST", "/recettes", recette(nom, nom === "Dinde A" ? "turque" : "levantine"), jeton)).body
    await call("PUT", `/semaines/${s}/recettes/${r.id}`, { portions }, jeton)
  }
  return call("POST", `/semaines/${s}/plan`, {}, jeton)
}

test("three answers make a trip: everybody comes with diet, dislikes and allergies, guests included", async () => {
  const { f } = await maison()
  const r = await prevoir(f.jeton, { invites: [{ nom: "Noé", profil: { allergenes: ["lait"] } }] })
  assert.equal(r.status, 201)
  assert.deepEqual(r.body.chevauche, [])
  const la = await moi(r.body.jeton)
  assert.deepEqual(la.membres.map((m: any) => [m.nom, m.telephone, m.suit, m.profil.part, m.profil.allergenes, m.preferences.exclus]), [
    ["Alex", true, true, 1, [], []], ["Sam", false, true, 1, [], []], ["Lina", false, true, 0.5, ["arachides"], ["coriandre"]], ["Noé", false, false, 1, ["lait"], []],
  ])
  assert.deepEqual([la.foyer.sejour.debut, la.foyer.sejour.fin], [DATES.debut, DATES.fin])
  // la veille du mercredi : le plan part du jour d'arrivée ; pas de questionnaire à refaire
  assert.deepEqual([la.foyer.reglages.jour_session, la.foyer.reglages.pret], [2, true])
  const w = await semaine(r.body.jeton)
  assert.deepEqual([w.debut_plan, w.objectif], ["2026-10-07", 14])
})

test("at home the meals of those away drop out, and an empty home has nothing to cook or buy", async () => {
  const { f, sam } = await maison()
  assert.equal((await semaine(f.jeton)).objectif, 35)
  // Alex part seul quatre repas
  await prevoir(f.jeton, { membres: [] })
  const w = await semaine(f.jeton)
  assert.equal(w.objectif, 31)
  assert.deepEqual(w.absents.map((x: any) => [x.jour, x.moment, x.noms, x.vide]), [[3, "soir", ["Alex"], false], [4, "midi", ["Alex"], false], [4, "soir", ["Alex"], false], [5, "midi", ["Alex"], false]])
  // toute la semaine suivante, personne : rien n'est proposé ni planifié
  await prevoir(sam.jeton, { nom: "La mer", debut: midi("2026-10-12"), fin: soir("2026-10-18") })
  const vide = await semaine(f.jeton, "2026-W42")
  assert.deepEqual([vide.objectif, vide.rapport, vide.absents.length, vide.absents.every((x: any) => x.vide)], [0, null, 14, true])
  const refus = await call("POST", "/semaines/2026-W42/proposer", {}, f.jeton)
  assert.deepEqual([refus.status, refus.body.erreurs], [409, ["personne n'est là cette semaine : ni repas ni courses à prévoir"]])
  assert.equal((await valider(f.jeton, 4, "2026-W42")).status, 409)
  assert.equal((await semaine(f.jeton, "2026-W43")).objectif, 35)
})

test("an allergy changed at home reaches the unfinished trip, and the trip can neither remove it nor send one home", async () => {
  const { f, lina } = await maison()
  const t = (await prevoir(f.jeton)).body
  const la = () => fiche(t.jeton, "Lina")
  const id = (await la()).id
  await call("PUT", `/membres/${id}`, { profil: { allergenes: ["arachides", "soja"] } }, t.jeton)
  await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides", "lait"], repas: Array(14).fill(null) }, preferences: { exclus: ["champignon"] } }, f.jeton)
  assert.deepEqual([(await la()).profil.allergenes.sort(), (await la()).preferences.exclus], [["arachides", "lait", "soja"], ["champignon"]])
  // ses repas là-bas ne suivent pas ceux de la maison
  assert.ok((await la()).profil.repas.every(Boolean))
  const refus = await call("PUT", `/membres/${id}`, { profil: { allergenes: ["soja"] } }, t.jeton)
  assert.equal(refus.status, 409)
  assert.match(refus.body.erreurs[0], /l'allergie de Lina vient de sa maison \(arachides, lait\)/)
  assert.deepEqual((await fiche(f.jeton, "Lina")).profil.allergenes, ["arachides", "lait"])
  // une allergie retirée à la maison (une erreur corrigée) quitte le séjour ; celle dite sur place reste
  await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides"] } }, f.jeton)
  assert.deepEqual((await la()).profil.allergenes.sort(), ["arachides", "soja"])
  // son propre profil, par l'autre route
  await call("PUT", "/moi/preferences", { exclus: ["fenouil"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  assert.deepEqual((await fiche(t.jeton, "Alex")).preferences.exclus, ["fenouil"])
  // fini à Paris, le dernier midi reste à prendre à Los Angeles (5 h 30 là-bas)
  heure = "2026-10-09T12:30:00Z"
  await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides", "sesame"] } }, f.jeton)
  assert.deepEqual((await la()).profil.allergenes.sort(), ["arachides", "sesame", "soja"])
  await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides"] } }, f.jeton)
  // le séjour fini partout garde ce qu'il était
  heure = "2026-10-10T13:00:00Z"
  await call("PUT", `/membres/${lina.id}`, { profil: { allergenes: ["arachides", "oeufs"] } }, f.jeton)
  assert.deepEqual((await la()).profil.allergenes.sort(), ["arachides", "soja"])
})

test("an allergy added at home after the trip's menu was validated shows up as blocking there", async () => {
  const { f, sam } = await maison()
  const t = (await prevoir(f.jeton)).body
  assert.equal((await valider(t.jeton, 5)).status, 200)
  await call("PUT", `/membres/${sam.membre.id}`, { profil: { allergenes: ["gluten"] } }, sam.jeton)
  const r = (await call("POST", "/recettes", recette("Pâtes", "italienne", { ingredients: [{ nom: "spaghetti", qte: 400, unite: "g" }] }), t.jeton))
  assert.equal(r.status, 201)
  const w = (await call("PUT", `/semaines/2026-W41/recettes/${r.body.id}`, { portions: 4 }, t.jeton)).body
  assert.equal(w.foyer_change, true)
  assert.ok(w.apercu.erreurs.some((e: any) => e.code === "allergene" && /Sam/.test(e.texte)))
})

test("the household that applies is the one of the next meal, and a finished trip stays readable", async () => {
  const { f, sam } = await maison()
  const t = (await prevoir(f.jeton)).body
  const vue = async (h: string, jeton = f.jeton) => {
    heure = h
    const b = (await call("GET", "/moi/espaces", undefined, jeton)).body
    return [b.applique === t.foyer.id ? "chalet" : b.applique === f.foyer.id ? "maison" : "?", b.espaces.map((e: any) => e.sejour.etat).join()]
  }
  assert.deepEqual(await vue("2026-10-07T11:00:00Z"), ["maison", "a_venir"])
  assert.deepEqual(await vue("2026-10-07T12:30:00Z"), ["chalet", "en_cours"])
  // Sam a son téléphone à la maison : le séjour lui apparaît sans code
  assert.deepEqual(await vue("2026-10-08T10:00:00Z", sam.jeton), ["chalet", "en_cours"])
  assert.deepEqual(await vue("2026-10-09T12:30:00Z"), ["maison", "fini"])
  const ouvert = await call("POST", `/moi/espaces/${t.foyer.id}`, undefined, sam.jeton)
  assert.deepEqual([ouvert.status, (await semaine(ouvert.body.jeton)).semaine], [200, "2026-W41"])
})

test("changing or cancelling a trip says what changes in the validated weeks and leaves them untouched", async () => {
  const { f } = await maison()
  const t = (await prevoir(f.jeton)).body
  assert.equal((await valider(f.jeton, 13)).status, 200)
  assert.equal((await valider(t.jeton, 5)).status, 200)
  const [avant, avantLa] = [(await semaine(f.jeton)).menu, (await semaine(t.jeton)).menu]
  const plus = (await call("PUT", "/foyer/sejour", { ...DATES, fin: soir("2026-10-09") }, t.jeton)).body
  assert.deepEqual(plus.changements.map((x: any) => [x.foyer.nom, x.semaine]), [["Maison", "2026-W41"], ["Le chalet", "2026-W41"]])
  assert.equal(plus.changements[0].textes[0], "Alex ne sera pas là : 1 repas en trop, vendredi soir")
  assert.equal(plus.changements[1].textes[0], "Alex sera là : 1 repas à prévoir, vendredi soir")
  const annule = (await call("POST", "/foyer/sejour/annuler", {}, t.jeton)).body
  assert.equal(annule.sejour.annule, true)
  assert.ok(annule.changements.some((x: any) => x.foyer.nom === "Maison" && x.textes[0] === "Alex sera là : 4 repas à prévoir, de mercredi soir à vendredi midi"))
  const w = await semaine(f.jeton)
  assert.deepEqual([w.menu, w.foyer_change, w.objectif, w.changements.length], [avant, true, 35, 3])
  assert.deepEqual((await semaine(t.jeton)).menu, avantLa)
  // de nouvelles dates le font reprendre ; le jour 1 de son plan validé ne bouge pas
  const repris = await call("PUT", "/foyer/sejour", { debut: midi("2026-10-08"), fin: midi("2026-10-09") }, t.jeton)
  assert.deepEqual([repris.body.sejour.annule, (await moi(t.jeton)).foyer.reglages.jour_session], [false, 2])
  assert.equal((await semaine(f.jeton)).objectif, 28)
})

test("overlapping trips are accepted, said, and each meal is counted in one place", async () => {
  const { f, sam } = await maison()
  const long = (await prevoir(f.jeton, { nom: "Long", debut: midi("2026-10-05"), fin: soir("2026-10-11") })).body
  const court = (await prevoir(f.jeton, { nom: "Court", debut: midi("2026-10-07"), fin: soir("2026-10-07"), membres: [sam.membre.id] })).body
  assert.deepEqual(court.chevauche.map((x: any) => [x.qui, x.nom]), [["Alex", "Long"], ["Sam", "Long"]])
  assert.deepEqual([(await semaine(long.jeton)).objectif, (await semaine(court.jeton)).objectif, (await semaine(f.jeton)).objectif], [31, 4, 0])
  assert.equal((await fiche(f.jeton, "Sam")).nom, "Sam")
})

test("back midweek, the home cooks on return instead of the Sunday nobody was there", async () => {
  const { f } = await maison()
  await prevoir(f.jeton, { debut: midi("2026-10-01"), fin: midi("2026-10-07") })
  const plan = await valider(f.jeton, 11)
  assert.deepEqual([plan.status, plan.body.objectif, plan.body.menu.premier_repas], [200, 23, { jour: 3, moment: "soir" }])
})

test("before everybody leaves, the fridge says what will not wait: planned portions, dates read on packs, leftovers", async () => {
  const { f } = await maison()
  assert.equal((await valider(f.jeton, 18)).status, 200)
  await call("PUT", "/semaines/2026-W41/courses/tomate", { coche: true, peremption: "2026-10-08" }, f.jeton)
  assert.equal((await semaine(f.jeton)).avant_depart, null)
  // tout le monde part du mardi soir au jeudi midi
  await prevoir(f.jeton, { debut: soir("2026-10-06"), fin: midi("2026-10-08") })
  heure = "2026-10-05T08:00:00Z"
  const { avant_depart: a } = await semaine(f.jeton)
  assert.deepEqual([a.depart, a.retour], [soir("2026-10-06"), soir("2026-10-08")])
  // cuisinée le dimanche 4, la dinde tient trois jours ; mardi soir et mercredi la servaient fraîche
  assert.ok(a.plats.length > 0 && a.plats.every((p: any) => p.jusqu_au === "2026-10-07" && p.congelable))
  assert.equal(a.plats.reduce((n: number, p: any) => n + p.parts, 0), 7.5)
  // déjà partis, il n'y a plus rien à en faire
  heure = "2026-10-07T08:00:00Z"
  assert.equal((await semaine(f.jeton)).avant_depart, null)
})

test("dates that make no sense are refused, and a trip starts from a home", async () => {
  const { f } = await maison()
  const dates = async (over: object) => (await prevoir(f.jeton, over)).status
  assert.deepEqual([await dates({ fin: midi("2026-10-07") }), await dates({ fin: midi("2027-03-01") }), await dates({ debut: midi("2026-08-01"), fin: soir("2026-08-31") }), await dates({ debut: { jour: "2026-02-30", moment: "midi" } })], [400, 400, 400, 400])
  assert.equal((await prevoir(f.jeton, { membres: [(await maison()).f.membre.id] })).status, 404)
  const t = (await prevoir(f.jeton)).body
  assert.deepEqual([(await prevoir(t.jeton)).status, (await call("PUT", "/foyer/sejour", DATES, f.jeton)).status, (await call("POST", "/foyer/sejour/annuler", {}, f.jeton)).status], [409, 409, 409])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { call, rawDb, newFoyer, repas, recette } from "./fixtures.ts"

test("choosing portions previews the week live, and validating stores the menu at once", async () => {
  const f = await newFoyer()
  const j = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  const vide = (await call("GET", "/semaines/2026-W41", undefined, j.jeton)).body
  assert.deepEqual([vide.objectif, vide.budget, vide.portions, vide.apercu, vide.propositions], [20, 100, 0, null, []])
  const choisir = async (id: string, portions: number) => (await call("PUT", `/semaines/2026-W41/recettes/${id}`, { portions }, f.jeton)).body
  const ids: string[] = []
  for (const [nom, cuisine] of [["Dinde A", "levantine"], ["Dinde B", "turque"], ["Dinde C", "grecque"], ["Dinde D", "marocaine"], ["Dinde E", "persane"]])
    ids.push((await call("POST", "/recettes", recette(nom, cuisine, nom === "Dinde D" ? { congelable: false, frigo_jours: 2 } : {}), f.jeton)).body.id)
  const un = await choisir(ids[0], 6)
  assert.deepEqual([un.portions, un.propositions.length], [6, 1])
  assert.ok(un.apercu.cout > 0 && un.apercu.articles > 0 && un.apercu.session_min === 30)
  for (const [i, n] of [[1, 6], [2, 4], [3, 4], [4, 0]] as const) await choisir(ids[i], n)
  const week = (await call("GET", "/semaines/2026-W41", undefined, j.jeton)).body
  assert.deepEqual([week.portions, week.propositions.length], [20, 5])
  assert.ok(week.apercu.cout > un.apercu.cout)
  assert.equal(week.menu, null)
  const plan = await call("POST", "/semaines/2026-W41/plan", {}, f.jeton)
  assert.equal(plan.status, 200)
  assert.equal(plan.body.session_statut, "prete")
  // 2 portions par repas du lundi midi au vendredi soir, en alternant ; ce qui se garde le moins (2 j, pas congelable) passe d'abord
  assert.deepEqual(plan.body.menu.plats.map((p: any) => [p.nom, p.portions]), [["Dinde A", 6], ["Dinde B", 6], ["Dinde C", 4], ["Dinde D", 4]])
  assert.deepEqual([plan.body.menu.plats[3].jours, plan.body.menu.plats[3].repas], [[1, 2], ["midi", "midi"]])
  assert.deepEqual([plan.body.menu.plats[0].jours, plan.body.menu.plats[0].repas], [[1, 2, 3], ["soir", "soir", "soir"]])
  assert.deepEqual(plan.body.menu.plats[2].jours, [4, 5])
  assert.deepEqual(plan.body.menu.plats[0].parts, [2, 2, 2])
  assert.deepEqual(plan.body.menu.plats[0].mangeurs[0], [f.membre.id, j.membre.id])
  assert.deepEqual([plan.body.menu.non_couverts, plan.body.menu.decalage, plan.body.inchange], [[], 0, false])
  assert.equal(plan.body.menu.plats[0].ingredients[0].qte, 780)
  assert.ok(plan.body.rapport.paid > 0)
  assert.match(plan.body.rapport.out, /COURSES/)
  const done = await call("PATCH", "/semaines/2026-W41/session/1", { fait: true }, j.jeton)
  assert.equal(done.status, 200)
  assert.equal((await call("GET", "/semaines/2026-W41", undefined, f.jeton)).body.menu.session[0].fait, true)
  const take = (n: number, body: unknown, jeton: string) => call("PATCH", `/semaines/2026-W41/session/${n}`, body, jeton)
  // chacun coche l'étape qu'il veut, dans l'ordre qu'il veut, et peut la décocher
  assert.equal((await take(3, { fait: true }, f.jeton)).status, 200)
  const both = (await take(2, { fait: true }, j.jeton)).body.session
  assert.deepEqual(both.slice(0, 3).map((st: any) => st.fait), [true, true, true])
  const undone = (await take(3, { fait: false }, j.jeton)).body.session
  assert.equal(undone[2].fait, false)
  assert.equal((await take(2, { prise: true }, f.jeton)).status, 400)
  assert.equal((await take(2, {}, f.jeton)).status, 400)
})

test("each idea carries the household's alerts, recomputed after a profile change; an allergy blocks and goes on the shopping list", async () => {
  const f = await newFoyer()
  const beurree = recette("Dinde beurrée", "levantine", { ingredients: [...recette("", "").ingredients, { nom: "beurre doux", qte: 20, unite: "g" }] })
  const r = (await call("POST", "/recettes", beurree, f.jeton)).body
  const semaine = async () => (await call("GET", "/semaines/2026-W51", undefined, f.jeton)).body
  await call("PUT", `/semaines/2026-W51/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.deepEqual((await semaine()).propositions[0].alertes, [])
  await call("PUT", `/membres/${f.membre.id}`, { profil: { regime: "vegetarien" } }, f.jeton)
  const ines = (await call("POST", "/membres", { nom: "Inès", profil: { allergenes: ["lait"] }, preferences: { a_eviter: ["tomates"] } }, f.jeton)).body
  const w = await semaine()
  assert.deepEqual(w.propositions[0].alertes, [
    "allergie d'Inès : lait (beurre doux)",
    "Alex ne la mangera pas (régime végétarien) : un autre plat lui sera servi",
    "Inès préfère éviter tomates : tomate",
  ])
  // Alex n'a rien à manger : chacun de ses repas bloque, au lieu d'une exclusion de toute la recette
  assert.deepEqual(w.apercu.erreurs.slice(0, 2), [
    { code: "allergene", bloquante: true, texte: "lait : beurre doux (Dinde beurrée), Inès" },
    { code: "repas", bloquante: true, texte: "lundi midi : rien pour Alex (régime végétarien)" },
  ])
  assert.equal(w.apercu.erreurs.length, 11)
  // valider est refusé tant qu'une erreur bloque, avec les erreurs de l'aperçu
  const refus = await call("POST", "/semaines/2026-W51/plan", {}, f.jeton)
  assert.deepEqual([refus.status, refus.body.erreurs], [409, w.apercu.erreurs.map((e: { texte: string }) => e.texte)])
  await call("PUT", `/membres/${f.membre.id}`, { profil: { regime: "omnivore" } }, f.jeton)
  const nature = (await call("POST", "/recettes", recette("Dinde nature", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/2026-W51/recettes/${r.id}`, { portions: 0 }, f.jeton)
  await call("PUT", `/semaines/2026-W51/recettes/${nature.id}`, { portions: 2 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W51/plan", {}, f.jeton)).body
  const verifier = (lignes: any[]) => Object.fromEntries(lignes.map((c) => [c.nom, c.verifier]))
  assert.deepEqual([verifier(plan.rapport.courses), verifier(plan.rapport.placard)], [{ "filet de dinde": [], "riz basmati": ["lait"], tomate: [] }, { "huile d'olive": ["lait"] }])
  // sans repas préparé, Inès ne mange rien de la session : ses contraintes ne comptent plus
  assert.equal((await semaine()).propositions[0].alertes.length, 2)
  await call("PUT", `/membres/${ines.id}`, { profil: { repas: repas(0) } }, f.jeton)
  assert.deepEqual((await semaine()).propositions[0].alertes, [])
})

test("a planned week comes back with its structured report", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Rapport", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W44/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W44", undefined, f.jeton)).body.rapport, null)
  await call("POST", "/semaines/2026-W44/plan", {}, f.jeton)
  const week = (await call("GET", "/semaines/2026-W44", undefined, f.jeton)).body
  assert.ok(week.rapport.courses.some((c: any) => c.nom === "filet de dinde"))
  assert.equal(week.rapport.planning[0].repas[0].plat, "Rapport")
})

test("weeks imported without quantities come back without a report instead of schema errors", async () => {
  const f = await newFoyer()
  await call("GET", "/semaines/2026-W48", undefined, f.jeton)
  // un menu historique sans quantités, tel que l'import le stocke
  const legacy = { semaine: "2026-W48", params: { portions: 0, plats: 1, budget: 0 }, plats: [{ nom: "Pitas", cuisine: "levantine" }] }
  await rawDb.query("update semaines set menu = $1::text::jsonb where semaine = '2026-W48' and foyer_id = $2", [JSON.stringify(legacy), f.foyer.id])
  const week = (await call("GET", "/semaines/2026-W48", undefined, f.jeton)).body
  assert.equal(week.menu.plats[0].nom, "Pitas")
  assert.equal(week.rapport, null)
  // y choisir un plat la replanifie sans lire les jours qu'elle n'a pas
  const r = (await call("POST", "/recettes", recette("Dinde A", "levantine"), f.jeton)).body
  assert.equal((await call("PUT", `/semaines/2026-W48/recettes/${r.id}`, { portions: 4 }, f.jeton)).status, 200)
})

test("imported weeks give their recipes the steps of the session, shared preparations included", async () => {
  const { readFileSync } = await import("node:fs")
  const { effective } = await import("../bc/catalogue.ts")
  const f = await newFoyer()
  const m = JSON.parse(readFileSync(new URL("../menus/2026-W40.json", import.meta.url), "utf8"))
  const ids: Record<string, string> = {}
  for (const p of m.plats) {
    const r = await call("POST", "/recettes", { nom: p.nom, cuisine: p.cuisine, portions: p.portions, ingredients: effective(m, p), etapes: [{ texte: effective(m, p).map((l: any) => l.nom).join(", "), min: 1 }], frigo_jours: p.frigo_jours, congelable: p.congelable }, f.jeton)
    ids[p.id] = r.body.id
    await call("PUT", `/semaines/${m.semaine}/recettes/${r.body.id}`, { portions: p.portions }, f.jeton)
  }
  await rawDb.query("update semaines set menu = $1::text::jsonb where foyer_id = $2 and semaine = $3", [JSON.stringify(m), f.foyer.id, m.semaine])
  // l'import laissait les recettes sans étapes, ce que POST /recettes refuse désormais
  await rawDb.query("update recettes set contenu = jsonb_set(contenu, '{etapes}', '[]') where foyer_id = $1", [f.foyer.id])
  await rawDb.exec(readFileSync(new URL("./migrations/005_etapes_importees.sql", import.meta.url), "utf8"))
  const all = (await call("GET", "/recettes", undefined, f.jeton)).body
  const joojeh = all.find((r: any) => r.id === ids.joojeh)
  assert.deepEqual(
    joojeh.etapes.map((e: any) => e.texte.slice(0, 12)),
    ["Four à 220 °", "Pickles : ém", "Joojeh : 600", "Sortir les l", "Joojeh : din", "Sauce : 1 kg"],
  )
  assert.equal(joojeh.etapes[0].min, 20)
  const burger = all.find((r: any) => r.id === ids.burger)
  assert.deepEqual(burger.etapes.map((e: any) => e.texte.slice(0, 8)), ["Pickles ", "Sauce : ", "Burgers "])
})

// une app à une heure donnée, pour la semaine en cours
const aLheure = (iso: string) => {
  const app = createApp({ now: () => new Date(iso), db: rawDb, data: loadData(new URL("..", import.meta.url)) })
  return async (method: string, path: string, body: unknown, jeton: string) => {
    const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${jeton}` }, body: body === undefined ? undefined : JSON.stringify(body) })
    return { status: res.status, body: await res.json() }
  }
}

test("the week in progress is served from the first meal not yet past, Paris time; a later week from Monday lunch; a Saturday session plans Sunday to Saturday", async () => {
  // mercredi 14 octobre 2026 (2026-W42), 15 h à Paris : le midi est passé
  const req = aLheure("2026-10-14T13:00:00Z")
  const f = await newFoyer()
  await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Anne" })
  const r = (await call("POST", "/recettes", recette("Milieu", "levantine"), f.jeton)).body
  assert.deepEqual([(await req("GET", "/semaines/2026-W42", undefined, f.jeton)).body.objectif, (await req("GET", "/semaines/2026-W43", undefined, f.jeton)).body.objectif], [10, 20])
  await req("PUT", `/semaines/2026-W42/recettes/${r.id}`, { portions: 10 }, f.jeton)
  const plat = (await req("POST", "/semaines/2026-W42/plan", {}, f.jeton)).body.menu.plats[0]
  assert.deepEqual([plat.jours[0], plat.repas[0], plat.jours.length], [3, "soir", 5])
  // à 21 h, le soir est passé aussi
  assert.equal((await aLheure("2026-10-14T19:00:00Z")("GET", "/semaines/2026-W42", undefined, f.jeton)).body.objectif, 8)

  await call("PUT", "/foyer/reglages", { jour_session: 6 }, f.jeton)
  await req("PUT", `/semaines/2026-W43/recettes/${r.id}`, { portions: 10 }, f.jeton)
  const w = (await req("POST", "/semaines/2026-W43/plan", {}, f.jeton)).body
  // le plan va du dimanche 18 au samedi 24 octobre : personne ne mange dimanche, lundi est le jour 2
  assert.deepEqual([w.menu.decalage, w.menu.depart, w.depart, w.debut_plan, w.menu.plats[0].jours.slice(0, 3)], [0, 7, 7, "2026-10-18", [2, 2, 3]])
  // préparé samedi, il tient jusqu'au mardi : le mercredi midi sort du congélateur
  assert.deepEqual(w.rapport.congelateur, ["Milieu : 2 portions pour mercredi midi → sortir mardi soir"])
})

test("a Tuesday session plans Wednesday to the next Tuesday, served from the first meal not yet past", async () => {
  // mercredi 14 octobre 2026, 15 h à Paris : le jour 1 du plan de 2026-W42, son midi est passé
  const req = aLheure("2026-10-14T13:00:00Z")
  const f = await newFoyer()
  await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Anne" })
  assert.equal((await call("PUT", "/foyer/reglages", { jour_session: 2 }, f.jeton)).status, 200)
  const r = (await call("POST", "/recettes", recette("Mardi", "levantine"), f.jeton)).body
  const w = (await req("PUT", `/semaines/2026-W42/recettes/${r.id}`, { portions: 18 }, f.jeton)).body
  // du lundi au vendredi à la maison : mercredi soir, jeudi, vendredi, puis lundi et mardi, 9 repas à deux
  assert.deepEqual([w.objectif, w.depart, w.debut_plan, w.apercu.depart, w.apercu.couverts.total], [18, 3, "2026-10-14", 3, 9])
  const plan = (await req("POST", "/semaines/2026-W42/plan", {}, f.jeton)).body
  assert.deepEqual([plan.menu.depart, plan.menu.decalage, plan.menu.plats[0].jours[0], plan.menu.plats[0].repas[0], plan.menu.plats[0].jours.at(-1)], [3, 0, 1, "soir", 7])
  // la semaine suivante commence mercredi 21 : rien n'est encore passé
  assert.equal((await req("GET", "/semaines/2026-W43", undefined, f.jeton)).body.objectif, 20)
})

test("the preview counts covered meals, shows the plan and the portion step; someone with nothing to eat blocks", async () => {
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { regime: "vegetarien" } }, f.jeton)
  const sam = (await call("POST", "/membres", { nom: "Sam" }, f.jeton)).body
  const poulet = (await call("POST", "/recettes", recette("Poulet", "levantine"), f.jeton)).body
  const w = (await call("PUT", `/semaines/2026-W40/recettes/${poulet.id}`, { portions: 6 }, f.jeton)).body
  assert.equal(w.pas, 2)
  assert.equal(w.apercu.couverts.servis, 0)
  assert.equal(w.apercu.couverts.total, 10)
  assert.deepEqual(w.apercu.couverts.manquants[0], { jour: 1, moment: "midi", noms: ["Alex"] })
  assert.deepEqual(w.apercu.couverts.manquants.at(-1), { jour: 5, moment: "soir", noms: ["Alex", "Sam"] })
  assert.ok(w.apercu.erreurs.some((e: { texte: string }) => e.texte === "lundi midi : rien pour Alex (régime végétarien)"))
  const servi = (moment: string) => ({ moment, id: poulet.id, plat: "Poulet", parts: 1, mangeurs: [sam.id], congele: false })
  assert.deepEqual(w.apercu.planning[0], { jour: 1, repas: [servi("midi"), servi("soir")] })

  const veg = recette("Légumes", "turque", { ingredients: [{ nom: "lentilles corail", qte: 300, unite: "g" }, { nom: "riz basmati", qte: 320, unite: "g" }, { nom: "tomate", qte: 800, unite: "g" }], froid: true })
  const legumes = (await call("POST", "/recettes", veg, f.jeton)).body
  assert.deepEqual([legumes.froid, poulet.froid], [true, false])
  await call("PUT", `/semaines/2026-W40/recettes/${poulet.id}`, { portions: 10 }, f.jeton)
  const pleine = (await call("PUT", `/semaines/2026-W40/recettes/${legumes.id}`, { portions: 10 }, f.jeton)).body
  assert.deepEqual(pleine.apercu.couverts, { servis: 10, total: 10, manquants: [] })
  assert.deepEqual(pleine.apercu.planning[0].repas.slice(0, 2).map((x: any) => [x.plat, x.mangeurs]), [["Poulet", [sam.id]], ["Légumes", [f.membre.id]]])
  assert.ok(pleine.apercu.erreurs.every((e: { texte: string }) => !/rien pour/.test(e.texte)))
})

test("the preview estimates the organised session and lists the checks to read before validating", async () => {
  const f = await newFoyer()
  await call("PUT", "/foyer/reglages", { session_max_min: 60, congelateur: 2 }, f.jeton)
  const etapes = [
    { texte: "Saisir la dinde dans une cocotte de 8 L, puis étaler les tomates sur une plaque 40x30.", min: 60 },
    { texte: "Mijoter dans la cocotte avec le riz basmati et l'huile, enfourner la plaque.", min: 50 },
  ]
  const r = (await call("POST", "/recettes", recette("Mijoté", "levantine", { etapes, frigo_jours: 3 }), f.jeton)).body
  const w = (await call("PUT", `/semaines/2026-W38/recettes/${r.id}`, { portions: 10 }, f.jeton)).body
  // 110 min de recettes bout à bout, ≈ 66 min une fois organisées, arrondies à 5 min
  assert.deepEqual([w.apercu.session_min, w.apercu.duree_batch], [110, 65])
  const c = Object.fromEntries(w.apercu.controles.map((x: any) => [x.cle, x]))
  assert.deepEqual(Object.keys(c), ["repas", "budget", "duree", "congelateur", "materiel", "allergenes", "equilibre"])
  assert.deepEqual(c.repas, { cle: "repas", ok: true, titre: "Repas couverts", detail: "10/10 repas" })
  assert.equal(c.budget.ok, true)
  assert.match(c.budget.detail, /^\d+,\d\d € \/ 100,00 €$/)
  assert.deepEqual([c.duree.ok, c.duree.detail], [false, "≈ 1 h 05 en batch / 1 h max"])
  // préparé dimanche, il tient jusqu'au mercredi : jeudi et vendredi sortent du congélateur
  assert.deepEqual([c.congelateur.ok, c.congelateur.detail], [false, "4 portions à congeler / place pour 2"])
  assert.deepEqual([c.materiel.ok, c.materiel.detail], [true, "cocotte 8 L, plaque 40×30"])
  assert.deepEqual([c.allergenes.ok, c.allergenes.detail], [true, "aucun repéré dans les recettes"])
  assert.equal(c.equilibre.ok, false)
  assert.match(c.equilibre.detail, /^pas de poisson · pas de légumineuses/)

  // place du congélateur inconnue : un avertissement qui ne bloque pas ; une allergie bloque et les produits emballés sont à vérifier ; un repas sans plat se voit
  await call("PUT", "/foyer/reglages", { congelateur: null }, f.jeton)
  await call("POST", "/membres", { nom: "Lina", profil: { allergenes: ["lait"] } }, f.jeton)
  const beurre = (await call("POST", "/recettes", recette("Beurrée", "turque", { ingredients: [{ nom: "lentilles corail", qte: 300, unite: "g" }, { nom: "beurre doux", qte: 20, unite: "g" }] }), f.jeton)).body
  const w2 = (await call("PUT", `/semaines/2026-W38/recettes/${beurre.id}`, { portions: 4 }, f.jeton)).body
  const c2 = Object.fromEntries(w2.apercu.controles.map((x: any) => [x.cle, x]))
  assert.equal(c2.congelateur.ok, false)
  assert.equal(w2.apercu.erreurs.some((e: { texte: string }) => e.texte.includes("congélateur")), false)
  assert.match(c2.congelateur.detail, /portions à congeler \(place du congélateur à renseigner dans Foyer\)$/)
  assert.equal(c2.allergenes.ok, false)
  assert.match(c2.allergenes.detail, /lait : beurre doux \(Beurrée\) — Lina/)
  assert.match(c2.allergenes.detail, /\d+ articles? emballés? à vérifier sur l'étiquette/)
  assert.equal(c2.repas.ok, false)
  assert.match(c2.repas.detail, /^7\/10 repas · manque jeudi soir \(Alex, Lina\), vendredi midi/)
  assert.doesNotMatch(c2.equilibre.detail, /légumineuses/)
})

test("a chosen recipe takes an optional cooking day of the plan: kept when only the portions change, removed with null", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Du soir", "levantine"), f.jeton)).body
  const put = (body: object) => call("PUT", `/semaines/2026-W44/recettes/${r.id}`, body, f.jeton)
  assert.equal((await put({ portions: 4 })).body.propositions[0].jour, null)
  assert.equal((await put({ portions: 4, jour: 3 })).body.propositions[0].jour, 3)
  assert.deepEqual([(await put({ portions: 6 })).body.propositions[0].jour, (await put({ portions: 6 })).body.propositions[0].portions], [3, 6])
  for (const jour of [0, 8, 2.5, "mardi"]) assert.equal((await put({ portions: 6, jour })).status, 400)
  assert.equal((await put({ portions: 6, jour: null })).body.propositions[0].jour, null)
})

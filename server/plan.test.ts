import { test } from "node:test"
import assert from "node:assert/strict"
import { AVANT, call, rawDb, newFoyer, repas, recette } from "./fixtures.ts"
import { createApp, loadData } from "./app.ts"
import { structurerExistantes } from "./etapes.ts"
import { hash } from "./http.ts"

test("validating without a chosen recipe or on an unknown week is refused", async () => {
  const f = await newFoyer()
  assert.equal((await call("POST", "/semaines/2026-W43/plan", {}, f.jeton)).status, 404)
  const r = (await call("POST", "/recettes", recette("Pas choisie", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/2026-W43/recettes/${r.id}`, { portions: 0 }, f.jeton)
  assert.equal((await call("POST", "/semaines/2026-W43/plan", {}, f.jeton)).status, 409)
  assert.equal((await call("GET", "/semaines/2026-43", undefined, f.jeton)).status, 400)
  assert.equal((await call("PUT", `/semaines/2026-W43/recettes/${r.id}`, { portions: 41 }, f.jeton)).status, 400)
  assert.equal((await call("PUT", "/semaines/2026-W43/recettes/pas-un-id", { portions: 2 }, f.jeton)).status, 404)
})

test("planning stores the estimated cost next to the menu", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Estime", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W47/recettes/${r.id}`, { portions: 2 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W47/plan", {}, f.jeton)).body
  assert.equal((await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body.menu.estime, plan.rapport.paid)
})

test("the preview only reports what must be fixed; validating serves the recipe's own steps, and revalidating unchanged keeps what is ticked", async () => {
  const f = await newFoyer()
  await call("PUT", "/foyer/reglages", { budget_max: 5 }, f.jeton)
  await call("PUT", "/moi/preferences", { exclus: ["riz basmati"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  const r = (await call("POST", "/recettes", recette("Exclue", "levantine"), f.jeton)).body
  const week = (await call("PUT", `/semaines/2026-W50/recettes/${r.id}`, { portions: 4 }, f.jeton)).body
  assert.ok(week.apercu.cout > 5)
  assert.ok(week.apercu.erreurs.length > 0 && week.apercu.erreurs.every((e: { bloquante: boolean; texte: string }) => e.bloquante && !e.texte.startsWith("[")))
  assert.ok(week.apercu.erreurs.some((e: { texte: string }) => /riz basmati/.test(e.texte)))
  await call("PUT", "/moi/preferences", { exclus: [], a_eviter: [], aime: [], notes: "" }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W50/plan", {}, f.jeton)).body
  assert.equal(plan.session_statut, "prete")
  assert.deepEqual(
    plan.menu.session.map((st: any) => [st.texte, st.min, st.pour]),
    r.etapes.map((e: any) => [e.texte, e.min, [r.id]]),
  )
  const coche = (await call("PATCH", "/semaines/2026-W50/session/1", { fait: true }, f.jeton)).body.session[0]
  assert.deepEqual([coche.fait, typeof coche.par, typeof coche.le], [true, "string", "string"])
  const apres = (await call("POST", "/semaines/2026-W50/plan", {}, f.jeton)).body
  assert.deepEqual([apres.inchange, apres.menu.session[0].fait], [true, true])
})

test("the number of cooks is a household setting, not the number of members", async () => {
  const f = await newFoyer()
  for (const nom of ["Seule A", "Seule B"]) {
    const r = (await call("POST", "/recettes", recette(nom, "levantine"), f.jeton)).body
    await call("PUT", `/semaines/2026-W46/recettes/${r.id}`, { portions: 2 }, f.jeton)
  }
  // deux recettes d'une étape de 30 min : l'une après l'autre seul, en même temps à deux
  assert.equal((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.apercu.session_min, 60)
  await call("PUT", "/foyer/reglages", { cuisiniers: 2 }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.apercu.session_min, 30)
})

test("a household change is flagged on the validated week and replanned; revalidating with no change says so", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Stable", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/2026-W39/recettes/${r.id}`, { portions: 10 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W39/plan", {}, f.jeton)).body
  assert.deepEqual([plan.inchange, plan.foyer_change], [false, false])
  assert.match(plan.menu.signature, /^[0-9a-f]{16}$/)
  assert.equal((await call("POST", "/semaines/2026-W39/plan", {}, f.jeton)).body.inchange, true)
  // une personne sans repas préparé ne change rien ; une qui mange, si
  await call("POST", "/membres", { nom: "Mamie", profil: { repas: repas(0) } }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W39", undefined, f.jeton)).body.foyer_change, false)
  const sam = (await call("POST", "/membres", { nom: "Sam", profil: { part: 0.5 } }, f.jeton)).body
  assert.equal((await call("GET", "/semaines/2026-W39", undefined, f.jeton)).body.foyer_change, true)
  const replan = (await call("POST", "/semaines/2026-W39/plan", {}, f.jeton)).body
  assert.deepEqual([replan.inchange, replan.foyer_change], [false, false])
  assert.deepEqual(replan.menu.plats[0].mangeurs[0], [f.membre.id, sam.id])
  await call("PUT", "/foyer/reglages", { jour_session: 5 }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W39", undefined, f.jeton)).body.foyer_change, true)
})

// une semaine validée à deux, sans orchestration : une étape par recette
const aDeux = async (semaine: string) => {
  const f = await newFoyer()
  const j = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  for (const [nom, cuisine] of [["Dinde A", "levantine"], ["Dinde B", "turque"]]) {
    const r = (await call("POST", "/recettes", recette(nom, cuisine), f.jeton)).body
    await call("PUT", `/semaines/${semaine}/recettes/${r.id}`, { portions: 10 }, f.jeton)
  }
  assert.equal((await call("POST", `/semaines/${semaine}/plan`, {}, f.jeton)).status, 200)
  return { f, j }
}

test("shared timers: added by one cook, seen by the other, deleted, and dropped 10 min after they ring", async () => {
  const { f, j } = await aDeux("2026-W44")
  const ajout = await call("POST", "/semaines/2026-W44/minuteurs", { nom: "Riz", minutes: 12 }, f.jeton)
  assert.equal(ajout.status, 201)
  const [m] = ajout.body.minuteurs
  assert.deepEqual([m.nom, m.par, m.fin], ["Riz", "Alex", new Date(AVANT().getTime() + 12 * 60_000).toISOString()])
  assert.deepEqual((await call("GET", "/semaines/2026-W44", undefined, j.jeton)).body.minuteurs, [m])
  assert.equal((await call("POST", "/semaines/2026-W44/minuteurs", { nom: "", minutes: 0 }, j.jeton)).status, 400)
  const lie = (await call("POST", "/semaines/2026-W44/minuteurs", { nom: "Four", minutes: 5, plat: "p1", etape: 2 }, j.jeton)).body.minuteurs.at(-1)
  assert.deepEqual([lie.plat, lie.etape], ["p1", 2])
  await call("DELETE", `/semaines/2026-W44/minuteurs/${lie.id}`, undefined, j.jeton)
  // remis après une étape décochée : sa fin d'origine, sans repasser par l'heure du téléphone
  const remettre = (fin: string) => call("POST", "/semaines/2026-W44/minuteurs", { nom: "Four", minutes: 9, fin }, j.jeton)
  const remis = (await remettre(lie.fin)).body.minuteurs.at(-1)
  assert.equal(remis.fin, lie.fin)
  await call("DELETE", `/semaines/2026-W44/minuteurs/${remis.id}`, undefined, j.jeton)
  assert.deepEqual([(await remettre("demain")).status, (await remettre(new Date(AVANT().getTime() + 25 * 3_600_000).toISOString())).status], [400, 400])
  // fini depuis plus de 10 min : plus servi
  await call("POST", "/semaines/2026-W44/minuteurs", { nom: "Œufs", minutes: 1 }, j.jeton)
  await rawDb.query(`update semaines set minuteurs = jsonb_set(minuteurs, '{1,fin}', '"2026-09-01T07:49:00.000Z"') where minuteurs @> '[{"nom":"Œufs"}]'`)
  assert.deepEqual((await call("GET", "/semaines/2026-W44", undefined, j.jeton)).body.minuteurs.map((x: any) => x.nom), ["Riz"])
  const suppr = await call("DELETE", `/semaines/2026-W44/minuteurs/${m.id}`, undefined, j.jeton)
  assert.deepEqual([suppr.status, suppr.body.minuteurs], [200, []])
  assert.equal((await call("DELETE", `/semaines/2026-W44/minuteurs/${m.id}`, undefined, j.jeton)).status, 404)
})

test("each dish comes with its box label: use-by date from the fridge, freezing date from the freezer", async () => {
  const { f } = await aDeux("2026-W46")
  const week = (await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body
  // session le dimanche 8 novembre ; la dinde tient 3 j au frigo, le reste part au congélateur
  assert.deepEqual(week.etiquettes, [
    { plat: week.menu.plats[0].id, nom: "Dinde A", frigo: "à consommer avant le mercredi 11 novembre au soir", limite: "2026-11-11", congelateur: "congelé le dimanche 8 novembre, à sortir la veille du jour prévu" },
    { plat: week.menu.plats[1].id, nom: "Dinde B", frigo: "à consommer avant le mercredi 11 novembre au soir", limite: "2026-11-11", congelateur: "congelé le dimanche 8 novembre, à sortir la veille du jour prévu" },
  ])
  assert.deepEqual((await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body.etiquettes, [])
})

test("two meals of the validated plan swap places, same dishes and shopping list; a swap that changes freezing is refused in French", async () => {
  const seul = await newFoyer()
  assert.equal((await call("PATCH", "/semaines/2026-W41/plan", { a: { jour: 1, moment: "midi" }, b: { jour: 1, moment: "soir" } }, seul.jeton)).status, 404)
  const { f } = await aDeux("2026-W45")
  const avant = (await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body
  const echange = (a: object, b: object) => call("PATCH", "/semaines/2026-W45/plan", { a, b }, f.jeton)
  // Dinde A tous les midis, Dinde B tous les soirs, du lundi au vendredi ; frais jusqu'au mercredi
  const apres = await echange({ jour: 1, moment: "midi" }, { jour: 2, moment: "soir" })
  assert.equal(apres.status, 200)
  const [a, b] = apres.body.menu.plats
  assert.deepEqual([a.jours.slice(0, 2), a.repas.slice(0, 2), b.jours.slice(0, 2), b.repas.slice(0, 2)], [[2, 2], ["soir", "midi"], [1, 1], ["soir", "midi"]])
  assert.deepEqual(apres.body.rapport.courses, avant.rapport.courses)
  assert.deepEqual(apres.body.menu.session, avant.menu.session)
  const refus = await echange({ jour: 3, moment: "midi" }, { jour: 5, moment: "soir" })
  assert.deepEqual([refus.status, refus.body.erreurs.length], [400, 2])
  assert.match(refus.body.erreurs[0], /^Dinde A : l'échange change ce qui part au congélateur/)
  assert.equal((await echange({ jour: 1, moment: "midi" }, { jour: 8, moment: "midi" })).status, 400)
  await call("GET", "/semaines/2026-W46", undefined, seul.jeton)
  assert.equal((await call("PATCH", "/semaines/2026-W46/plan", { a: { jour: 1, moment: "midi" }, b: { jour: 2, moment: "midi" } }, seul.jeton)).status, 409)
})

test("a plan validated before structured steps keeps its fingerprint: revalidating, before and after the startup structuring, keeps what is ticked", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Avant la structure", "levantine", { etapes: [{ texte: "Mijoter 20 min. la dinde, le riz basmati, les tomates et l'huile.", min: 25 }] }), f.jeton)).body
  assert.deepEqual(r.etapes[0].minuteurs, [{ min: 20 }])
  // la recette telle qu'écrite avant la structure, choisie puis validée
  await rawDb.query("update recettes set contenu = jsonb_set(contenu, '{etapes}', $1::text::jsonb) where id = $2", [JSON.stringify([{ texte: "Mijoter 20 min.", min: 25 }]), r.id])
  await call("PUT", `/semaines/2026-W51/recettes/${r.id}`, { portions: 4 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W51/plan", {}, f.jeton)).body
  assert.deepEqual(plan.menu.session[0].gestes, [[{ texte: "Mijoter " }, { valeur: 20, unite: "min" }, { texte: "." }]])
  await call("PATCH", "/semaines/2026-W51/session/1", { fait: true }, f.jeton)
  // l'empreinte de l'ancien code : la sélection relue de Postgres (étapes en { min, texte }), hachée telle quelle
  const props = await rawDb.query<{ recette_id: string; contenu: Record<string, unknown>; portions: number }>(
    "select p.recette_id, r.contenu, p.portions from propositions p join recettes r on r.id = p.recette_id join semaines s on s.id = p.semaine_id where s.id = (select semaine_id from propositions where recette_id = $1) and p.portions > 0 order by p.cree_le, p.id",
    [r.id],
  )
  const ancienne = hash(JSON.stringify(props.map((p) => ({ id: p.recette_id, ...p.contenu, froid: p.contenu.froid ?? false, choisies: p.portions }))))
  await rawDb.query("update semaines set menu = jsonb_set(menu, '{empreinte}', to_jsonb($1::text)) where id = (select semaine_id from propositions where recette_id = $2)", [ancienne, r.id])
  for (const remplir of [false, true]) {
    if (remplir) await structurerExistantes(rawDb)
    const apres = (await call("POST", "/semaines/2026-W51/plan", {}, f.jeton)).body
    assert.deepEqual([remplir, apres.inchange, apres.menu.session[0].fait], [remplir, true, true])
  }
})

test("a stored session, gestures written before the marking, reads with its ingredients marked, without being rewritten", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Marquage", "levantine", { ingredients: [{ nom: "riz basmati", qte: 320, unite: "g" }], etapes: [{ texte: "Cuire le riz basmati, puis le riz encore", min: 15 }] }), f.jeton)).body
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 4 }, f.jeton)
  await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)
  const [stockee] = await rawDb.query<{ gestes: unknown }>(
    "select menu->'session'->0->'gestes' as gestes from semaines where semaine = '2026-W45' and foyer_id = (select foyer_id from membres where id = $1)",
    [f.membre.id],
  )
  assert.deepEqual(stockee.gestes, [[{ texte: "Cuire le riz basmati, puis le riz encore" }]])
  const marques = [[{ texte: "Cuire le " }, { texte: "riz basmati", ingredient: "riz basmati" }, { texte: ", puis le riz encore" }]]
  assert.deepEqual((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.menu.session[0].gestes, marques)
  assert.deepEqual((await call("PATCH", "/semaines/2026-W45/session/1", { fait: true }, f.jeton)).body.session[0].gestes, marques)
})

// au ski à dix du dimanche 27 décembre : dîners du dimanche au jeudi, déjeuners du lundi au vendredi (grille du lundi midi au dimanche soir)
const SKI = Array.from({ length: 14 }, (_, i) => ([13, 1, 3, 5, 7, 0, 2, 4, 6, 8].includes(i) ? "maison" : null))
const SOIRS = [["Lentilles", "française"], ["Tartes", "italienne"], ["Chili", "mexicaine"], ["Curry", "indienne"], ["Raclette", "savoyarde"]]
// les soirs du dimanche au jeudi, en jours de la semaine (1 lundi … 7 dimanche)
const JOURS = [7, 1, 2, 3, 4]
// la raclette du jeudi a son fromage, qui se garde 14 jours une fois acheté
const fromage = { ingredients: [...recette("", "").ingredients, { nom: "raclette", qte: 800, unite: "g" }] }

// huit adultes et deux enfants (demi-part), session le samedi : le plan part le dimanche ; cinq recettes qui ne se congèlent pas et tiennent 2 j
async function chalet() {
  const f = await newFoyer("Chalet", "Adulte 1")
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: SKI } }, f.jeton)
  const autres = [...Array.from({ length: 7 }, (_, n) => ({ nom: `Adulte ${n + 2}`, profil: { repas: SKI } })), ...["Enfant 1", "Enfant 2"].map((nom) => ({ nom, profil: { part: 0.5, repas: SKI } }))]
  for (const m of autres) await call("POST", "/membres", m, f.jeton)
  await call("PUT", "/foyer/reglages", { jour_session: 6, budget_max: 1000 }, f.jeton)
  const ids: string[] = []
  for (const [nom, cuisine] of SOIRS) ids.push((await call("POST", "/recettes", recette(nom, cuisine, { frigo_jours: 2, congelable: false, ...(nom === "Raclette" ? fromage : {}) }), f.jeton)).body.id)
  return { f, ids }
}

// chaque soir une recette en double, son reste le lendemain midi
test("a trip where each recipe is cooked on its own evening: served at that dinner and the next lunch, keeping from that day", async () => {
  const { f, ids } = await chalet()
  const choisir = async (jour: (k: number) => object) => {
    for (const [k, id] of ids.entries()) await call("PUT", `/semaines/2026-W53/recettes/${id}`, { portions: 18, ...jour(k) }, f.jeton)
  }
  // tout cuisiné à la session du samedi, rien ne tient jusqu'à jeudi : le planning laisse 7 repas sur 10 sans plat
  await choisir(() => ({}))
  const sansJour = (await call("GET", "/semaines/2026-W53", undefined, f.jeton)).body
  assert.deepEqual([sansJour.apercu.couverts.servis, sansJour.apercu.couverts.total], [3, 10])
  await choisir((k) => ({ jour: JOURS[k] }))
  const week = (await call("GET", "/semaines/2026-W53", undefined, f.jeton)).body
  assert.deepEqual([week.depart, week.debut_plan], [7, "2026-12-27"])
  const noms = SOIRS.map(([nom]) => nom)
  assert.deepEqual(week.propositions.map((p: any) => [p.recette.nom, p.portions, p.jour]), noms.map((nom, k) => [nom, 18, JOURS[k]]))
  assert.deepEqual(week.apercu.erreurs, [])
  const plan = await call("POST", "/semaines/2026-W53/plan", {}, f.jeton)
  assert.equal(plan.status, 200, JSON.stringify(plan.body))
  assert.deepEqual(
    plan.body.menu.plats.map((p: any) => [p.nom, p.jour_cuisson, p.jours, p.repas, p.parts, p.mangeurs.map((m: string[]) => m.length)]),
    noms.map((nom, k) => [nom, k + 1, [k + 1, k + 2], ["soir", "midi"], [9, 9], [10, 10]]),
  )
  assert.deepEqual([plan.body.menu.non_couverts, plan.body.rapport.errors.filter((e: any) => e.bloquante)], [[], []])
  assert.ok(plan.body.rapport.planning.every((j: any) => j.repas.every((r: any) => !r.congele)))
  // l'étiquette de la raclette compte depuis jeudi 31 décembre, pas depuis la session du samedi
  assert.match(plan.body.etiquettes.find((e: any) => e.nom === "Raclette").frigo, /samedi 2 janvier/)
})

test("on the trip, shopping on 12/12 buys dry goods at once and Thursday's cheese from 17/12, the first day it keeps until it is cooked", async () => {
  const { f, ids } = await chalet()
  for (const [k, id] of ids.entries()) await call("PUT", `/semaines/2026-W53/recettes/${id}`, { portions: 18, jour: JOURS[k] }, f.jeton)
  await call("POST", "/semaines/2026-W53/plan", {}, f.jeton)
  const week = (await call("PUT", "/semaines/2026-W53/date-courses", { date: "2026-12-12" }, f.jeton)).body
  const ligne = (nom: string) => week.rapport.courses.find((c: any) => c.nom === nom)
  const champs = (nom: string) => [ligne(nom).premiere_cuisson, ligne(nom).derniere_cuisson, ligne(nom).se_garde, ligne(nom).acheter_des]
  assert.deepEqual(champs("raclette"), ["2026-12-31", "2026-12-31", false, "2026-12-17"])
  // le riz sert du dimanche 27 au jeudi 31 et se garde six mois
  assert.deepEqual(champs("riz basmati").slice(0, 3), ["2026-12-27", "2026-12-31", true])
  assert.ok(ligne("riz basmati").acheter_des <= "2026-12-12")
  // le fromage d'un emballage qui périme le 30 ne tiendrait pas jusqu'au jeudi soir
  const coche = (await call("PUT", "/semaines/2026-W53/courses/raclette", { coche: true, peremption: "2026-12-30" }, f.jeton)).body
  assert.equal(coche.peremption_courte, true)
  // la tomate (5 j) des cinq soirs tient en un achat dès le 26 ; la dinde (2 j) en demande deux, pour le 27-29 puis le 30-31
  assert.deepEqual([ligne("tomate").achats, ligne("filet de dinde").achats, ligne("filet de dinde").se_garde], [["2026-12-26"], ["2026-12-27", "2026-12-29"], false])
  // un seul emballage ne couvre que le premier achat : périmé le 29, il tient ; le 28, non
  const dinde = async (peremption: string) => (await call("PUT", "/semaines/2026-W53/courses/filet%20de%20dinde", { coche: true, peremption }, f.jeton)).body.peremption_courte
  assert.deepEqual([await dinde("2026-12-29"), await dinde("2026-12-28")], [false, true])
})

test("on the trip, shopping again on 29/12 is accepted, and what was already cooked before it is set apart", async () => {
  const { f, ids } = await chalet()
  for (const [k, id] of ids.entries()) await call("PUT", `/semaines/2026-W53/recettes/${id}`, { portions: 18, jour: JOURS[k] }, f.jeton)
  await call("POST", "/semaines/2026-W53/plan", {}, f.jeton)
  const courses = await call("PUT", "/semaines/2026-W53/date-courses", { date: "2026-12-29" }, f.jeton)
  assert.equal(courses.status, 200)
  const ligne = (nom: string) => courses.body.rapport.courses.find((c: any) => c.nom === nom)
  assert.deepEqual([ligne("tomate").cuisson_avant_courses, ligne("tomate").se_garde, ligne("raclette").cuisson_avant_courses, ligne("raclette").se_garde], ["2026-12-27", false, null, true])
  // après le dernier soir du séjour, des courses ne servent plus
  assert.equal((await call("PUT", "/semaines/2026-W53/date-courses", { date: "2027-01-01" }, f.jeton)).status, 400)
})

test("a cooking evening is a weekday: changing the session day moves the plan, not the evening", async () => {
  const { f, ids } = await chalet()
  await call("PUT", `/semaines/2026-W53/recettes/${ids[1]}`, { portions: 18, jour: 1 }, f.jeton)
  const lundi = (jours: any) => (jours.menu.plats as any[]).find((p) => p.id === ids[1])
  assert.deepEqual(lundi((await call("POST", "/semaines/2026-W53/plan", {}, f.jeton)).body).jour_cuisson, 2)
  // session le dimanche : le plan part le lundi, la recette reste celle du lundi soir, désormais jour 1
  await call("PUT", "/foyer/reglages", { jour_session: 7 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W53/plan", {}, f.jeton)).body
  assert.deepEqual([plan.depart, plan.propositions.find((p: any) => p.recette.id === ids[1]).jour], [1, 1])
  assert.deepEqual([lundi(plan).jour_cuisson, lundi(plan).jours[0], lundi(plan).repas[0]], [1, 1, "soir"])
})

test("an evening already past when the week is planned midway is flagged under its recipe", async () => {
  // mercredi 9 décembre à 15 h à Paris : le premier repas servi de la semaine 2026-W50 est mercredi soir
  const appli = createApp({ now: () => new Date("2026-12-09T14:00:00Z"), db: rawDb, data: loadData(new URL("..", import.meta.url)) })
  const f = await newFoyer()
  const req = async (method: string, path: string, body: unknown) =>
    (await appli.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${f.jeton}` }, body: JSON.stringify(body) })).json()
  await req("PUT", `/membres/${f.membre.id}`, { profil: { repas: Array(14).fill("maison") } })
  const r = await req("POST", "/recettes", recette("Chili", "mexicaine", { portions: 4, frigo_jours: 2, congelable: false }))
  const alertes = async (jour: number) => (await req("PUT", `/semaines/2026-W50/recettes/${r.id}`, { portions: 4, jour })).apercu.alertes.map((a: any) => [a.texte, a.bloquante])
  assert.deepEqual(await alertes(1), [["Chili : cuisinée lundi soir, déjà passé : la semaine ne sert qu'à partir de mercredi soir", false]])
  assert.deepEqual(await alertes(3), [])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadAdded, loadData } from "./app.ts"
import { AVANT, call, newFoyer, rawDb, recette } from "./fixtures.ts"

test("shopping ticks are shared by the household, and a tick whose purchase changed since is no longer up to date", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  const r = (await call("POST", "/recettes", recette("Courses", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 2 }, f.jeton)
  const riz = (await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)).body.rapport.courses.find((c: any) => c.nom === "riz basmati")
  const put = await call("PUT", "/semaines/2026-W45/courses/riz%20basmati", { coche: true, achat: riz.achat }, f.jeton)
  assert.deepEqual([put.status, put.body], [200, { nom: "riz basmati", coche: true, acheter: false, achat: riz.achat, par: "Alex", peremption: null, peremption_courte: false }])
  let week = (await call("GET", "/semaines/2026-W45", undefined, sam.jeton)).body
  assert.deepEqual(week.cochees, [{ nom: "riz basmati", achat: riz.achat, par: "Alex", acheter: false, a_jour: true, peremption: null, peremption_courte: false }])

  // plus de portions, plus de riz : la coche d'avant ne vaut plus
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 8 }, f.jeton)
  await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)
  week = (await call("GET", "/semaines/2026-W45", undefined, sam.jeton)).body
  assert.notEqual(week.rapport.courses.find((c: any) => c.nom === "riz basmati").achat, riz.achat)
  assert.deepEqual(week.cochees, [{ nom: "riz basmati", achat: riz.achat, par: "Alex", acheter: false, a_jour: false, manque: "1 × 1000 g", manque_cout: 1.93, peremption: null, peremption_courte: false }])

  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz%20basmati", { coche: false }, sam.jeton)).status, 200)
  assert.deepEqual((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.cochees, [])
  const autre = await newFoyer("Autres", "Zoé")
  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz", { coche: true }, autre.jeton)).status, 404)
  assert.equal((await call("PUT", "/semaines/2026-W45/courses/riz", { coche: "oui" }, f.jeton)).status, 400)
})

test("personal items are added, ticked and removed by anyone in the household", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body
  await call("GET", "/semaines/2026-W46", undefined, f.jeton)
  const a = await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: " pain " }, sam.jeton)
  assert.deepEqual([a.status, a.body], [201, { id: a.body.id, nom: "pain", par: "Sam", coche: false, rayon: null }])
  const p = await call("PATCH", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, { coche: true }, f.jeton)
  assert.deepEqual([p.status, p.body], [200, { id: a.body.id, nom: "pain", par: "Sam", coche: true, rayon: null }])
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.ajouts, [p.body])

  const champi = await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "Champignons de Paris 400 g (raclette)" }, f.jeton)
  assert.equal(champi.body.rayon, "Fruits et légumes")
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.ajouts.map((x: any) => x.rayon), [null, "Fruits et légumes"])
  await call("DELETE", `/semaines/2026-W46/courses/ajouts/${champi.body.id}`, undefined, f.jeton)

  // renvoyé après une réponse perdue, un article garde l'id du téléphone et ne se double pas
  const id = "7d9f3c1e-5b1a-4a55-9d0b-0f7f6f1c2a10"
  for (let i = 0; i < 2; i++) assert.deepEqual((await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "piles", id }, f.jeton)).body.id, id)
  assert.equal((await call("GET", "/semaines/2026-W46", undefined, f.jeton)).body.ajouts.filter((x: any) => x.nom === "piles").length, 1)
  assert.equal((await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "piles", id: "pas-un-uuid" }, f.jeton)).status, 400)

  const autre = await newFoyer("Autres", "Zoé")
  await call("GET", "/semaines/2026-W46", undefined, autre.jeton)
  assert.equal((await call("PATCH", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, { coche: false }, autre.jeton)).status, 404)
  assert.equal((await call("DELETE", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, undefined, autre.jeton)).status, 404)
  assert.equal((await call("DELETE", "/semaines/2026-W46/courses/ajouts/pas-un-uuid", undefined, f.jeton)).status, 404)
  // l'id d'un article d'un autre foyer ne le montre ni ne le change
  assert.equal((await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "vol", id }, autre.jeton)).status, 404)
  assert.equal((await call("DELETE", `/semaines/2026-W46/courses/ajouts/${id}`, undefined, f.jeton)).status, 204)
  assert.equal((await call("POST", "/semaines/2026-W46/courses/ajouts", { nom: "" }, f.jeton)).status, 400)
  assert.equal((await call("DELETE", `/semaines/2026-W46/courses/ajouts/${a.body.id}`, undefined, f.jeton)).status, 204)
  assert.deepEqual((await call("GET", "/semaines/2026-W46", undefined, sam.jeton)).body.ajouts, [])
})

test("a pantry line priced as a whole item can be put on the list and in its total; water is never bought; leftovers come with a storage tip", async () => {
  const f = await newFoyer()
  const ingredients = [...recette("x", "x").ingredients, { nom: "eau", qte: 500, unite: "ml" }, { nom: "cumin", qte: 1, unite: "cs" }]
  const r = (await call("POST", "/recettes", recette("Placard", "levantine", { portions: 2, ingredients }), f.jeton)).body
  await call("PUT", `/semaines/2026-W47/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.deepEqual((await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body.restes, [])
  await call("POST", "/semaines/2026-W47/plan", {}, f.jeton)
  let week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.ok(![...week.rapport.courses, ...week.rapport.placard].some((x: any) => x.nom === "eau"))
  const huile = week.rapport.placard.find((x: any) => x.nom === "huile d'olive")
  assert.ok(huile.cout > 0 && huile.achat && huile.acheter === false)
  assert.equal(week.rapport.placard.find((x: any) => x.nom === "cumin").quantite, "6 g (~1 cs)")
  assert.equal(week.total_courses, week.rapport.paid)
  assert.ok(week.restes.length > 0 && week.restes.every((x: any) => x.nom && x.quantite && x.conseil))
  assert.deepEqual(week.restes, week.rapport.restes)

  const put = await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: false, acheter: true }, f.jeton)
  assert.deepEqual(put.body, { nom: "huile d'olive", coche: false, acheter: true, achat: null, par: "Alex", peremption: null, peremption_courte: false })
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.equal(week.rapport.placard.find((x: any) => x.nom === "huile d'olive").acheter, true)
  assert.equal(week.total_courses, Math.round((week.rapport.paid + huile.cout) * 100) / 100)
  assert.deepEqual(week.cochees, [])
  // achetée : cochée, et toujours à acheter
  await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: true, achat: huile.achat }, f.jeton)
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.deepEqual(week.cochees, [{ nom: "huile d'olive", achat: huile.achat, par: "Alex", acheter: true, a_jour: true, peremption: null, peremption_courte: false }])
  await call("PUT", "/semaines/2026-W47/courses/huile%20d'olive", { coche: false, acheter: false }, f.jeton)
  week = (await call("GET", "/semaines/2026-W47", undefined, f.jeton)).body
  assert.deepEqual([week.cochees, week.rapport.placard.find((x: any) => x.nom === "huile d'olive").acheter, week.total_courses], [[], false, week.rapport.paid])
})

const veille = (date: string, jours = 1) => new Date(Date.parse(`${date}T00:00:00Z`) - jours * 86_400_000).toISOString().slice(0, 10)

test("shopping ahead: the week keeps a shopping date, each line says whether it keeps until it is cooked and from when to buy it", async () => {
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("Avance", "levantine", { portions: 2 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W45/recettes/${r.id}`, { portions: 2 }, f.jeton)
  let week = (await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)).body
  const ligne = (nom: string) => week.rapport.courses.find((c: any) => c.nom === nom)
  // pas de date choisie ni de jour habituel : le jour même (l'horloge des tests, 1er septembre)
  assert.equal(week.date_courses, "2026-09-01")
  assert.deepEqual([ligne("riz basmati").se_garde, ligne("filet de dinde").se_garde], [true, false])
  const dinde = ligne("filet de dinde")
  const session = veille(week.debut_plan)
  assert.equal(dinde.garde_jours, 2)
  assert.deepEqual([dinde.perissable, ligne("riz basmati").perissable], [true, false])
  // cru, il sert le jour de la session, pas le jour du repas
  assert.deepEqual([dinde.premiere_cuisson, dinde.derniere_cuisson], [session, session])
  assert.equal(dinde.acheter_des, veille(session, 2))

  week = (await call("PUT", "/semaines/2026-W45/date-courses", { date: dinde.acheter_des }, f.jeton)).body
  assert.deepEqual([week.date_courses, ligne("filet de dinde").se_garde], [dinde.acheter_des, true])
  assert.equal((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.date_courses, dinde.acheter_des)
  assert.equal((await call("PUT", "/semaines/2026-W45/date-courses", { date: session }, f.jeton)).status, 200)
  assert.equal((await call("PUT", "/semaines/2026-W45/date-courses", { date: "11/12/2026" }, f.jeton)).status, 400)
  // des courses après la session ne la nourrissent plus ; une date hors du calendrier de l'app est refusée
  const apres = await call("PUT", "/semaines/2026-W45/date-courses", { date: week.debut_plan }, f.jeton)
  assert.deepEqual([apres.status, apres.body.erreurs], [400, [`courses le ${week.debut_plan} : après la dernière cuisson, le ${session}, elles ne serviraient plus à cuisiner cette semaine`]])
  for (const date of ["0001-01-01", "9999-12-31"]) assert.equal((await call("PUT", "/semaines/2026-W45/date-courses", { date }, f.jeton)).status, 400)
  assert.equal((await call("PUT", "/semaines/2026-W45/date-courses", { date: null }, f.jeton)).body.date_courses, "2026-09-01")
  // sans date choisie, le jour habituel des courses : le dernier avant la session, ou la session elle-même
  const jourSession = new Date(`${session}T00:00:00Z`).getUTCDay() || 7
  await call("PUT", "/foyer/reglages", { jour_courses: jourSession }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.date_courses, session)
  await call("PUT", "/foyer/reglages", { jour_courses: (jourSession % 7) + 1 }, f.jeton)
  assert.equal((await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body.date_courses, veille(session, 6))

  // la date lue sur l'emballage : trop courte si elle tombe avant le jour où l'article est cuisiné, même si le plat se mange plus tard
  const put = (body: object) => call("PUT", "/semaines/2026-W45/courses/filet%20de%20dinde", { coche: true, achat: dinde.achat, ...body }, f.jeton)
  const courte = await put({ peremption: veille(session) })
  assert.deepEqual([courte.status, courte.body.peremption, courte.body.peremption_courte], [200, veille(session), true])
  assert.equal((await put({})).body.peremption, veille(session), "cocher sans date garde celle déjà lue")
  week = (await call("GET", "/semaines/2026-W45", undefined, f.jeton)).body
  assert.deepEqual(week.cochees.map((x: any) => [x.nom, x.peremption_courte]), [["filet de dinde", true]])
  assert.equal((await put({ peremption: session })).body.peremption_courte, false)
  assert.equal((await put({ peremption: "demain" })).status, 400)
  assert.equal((await put({ peremption: "9999-12-31" })).status, 400)
  await call("PUT", "/semaines/2026-W45/courses/filet%20de%20dinde", { coche: false }, f.jeton)
  assert.equal((await put({})).body.peremption, null, "décochée, la date est oubliée")
})

test("a learned ingredient gets the shelf life of its shelf on the shopping list", async () => {
  const f = await newFoyer()
  const yuzu = { cat: "fruit", unite: "piece", prix: 1.5, poids_piece: 80, rayon: "Fruits et légumes" }
  await rawDb.query("insert into ingredients (nom, item, foyer_id) values ('yuzu', $1::text::jsonb, $2)", [JSON.stringify(yuzu), f.foyer.id])
  const data = loadData(new URL("..", import.meta.url))
  await loadAdded(rawDb, data.catalog)
  const appli = createApp({ now: AVANT, db: rawDb, data })
  const req = async (method: string, path: string, body?: unknown) =>
    (await appli.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${f.jeton}` }, body: body === undefined ? undefined : JSON.stringify(body) })).json()
  const ingredients = [...recette("x", "x").ingredients, { nom: "yuzu", qte: 1, unite: "piece" }]
  const r = await req("POST", "/recettes", recette("Yuzu", "levantine", { portions: 2, ingredients }))
  await req("PUT", `/semaines/2026-W46/recettes/${r.id}`, { portions: 2 })
  const week = await req("POST", "/semaines/2026-W46/plan", {})
  assert.equal(week.rapport.courses.find((c: any) => c.nom === "yuzu").garde_jours, 5)
})

// mercredi 9 décembre 2026 à Paris : la semaine 2026-W50 part du lundi 7 et sa session (dimanche 6) est passée
async function enRetard(heureUtc: string) {
  const appli = createApp({ now: () => new Date(`2026-12-09T${heureUtc}:00Z`), db: rawDb, data: loadData(new URL("..", import.meta.url)) })
  const req = async (method: string, path: string, body: unknown, jeton: string) => {
    const res = await appli.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${jeton}` }, body: JSON.stringify(body) })
    return { status: res.status, body: await res.json() }
  }
  const f = await newFoyer()
  const r = (await call("POST", "/recettes", recette("En retard", "levantine", { portions: 2 }), f.jeton)).body
  await req("PUT", `/semaines/2026-W50/recettes/${r.id}`, { portions: 4 }, f.jeton)
  const plan = (await req("POST", "/semaines/2026-W50/plan", {}, f.jeton)).body
  const courses = (date: string) => req("PUT", "/semaines/2026-W50/date-courses", { date }, f.jeton).then((x) => x.status)
  return { plan, courses, premier: [plan.menu.premier_repas, plan.menu.plats[0].jours[0], plan.menu.plats[0].repas[0]], etiquette: plan.etiquettes[0].frigo }
}

test("a week planned late whose first served meal is a dinner cooks that day: shopping that day passes, labels count from it", async () => {
  // 15 h : le déjeuner est passé, le premier repas servi est mercredi soir
  const { plan, courses, premier, etiquette } = await enRetard("14:00")
  assert.deepEqual(premier, [{ jour: 3, moment: "soir" }, 3, "soir"])
  assert.equal(plan.date_courses, "2026-12-09")
  assert.deepEqual([await courses("2026-12-09"), await courses("2026-12-10")], [200, 400])
  assert.equal(plan.rapport.courses.find((c: any) => c.nom === "filet de dinde").premiere_cuisson, "2026-12-09")
  assert.equal(etiquette, "à consommer avant le samedi 12 décembre au soir")
})

test("a week planned late whose first served meal is a lunch can still be shopped for that morning", async () => {
  // mercredi 9 h, le premier repas servi est ce midi : mardi est passé, les courses se font ce matin ; l'étiquette, elle, compte au plus court
  const { plan, courses, premier, etiquette } = await enRetard("08:00")
  assert.deepEqual(premier, [{ jour: 3, moment: "midi" }, 3, "midi"])
  assert.deepEqual([await courses("2026-12-09"), await courses("2026-12-10")], [200, 400])
  const dinde = plan.rapport.courses.find((c: any) => c.nom === "filet de dinde")
  assert.deepEqual([dinde.premiere_cuisson, dinde.cuisson_avant_courses], ["2026-12-09", null])
  assert.equal(etiquette, "à consommer avant le vendredi 11 décembre au soir")
})

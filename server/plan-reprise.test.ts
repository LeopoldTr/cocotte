import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { AVANT, call, newFoyer, rawDb, recette } from "./fixtures.ts"

test("changing portions on a validated week keeps swapped meals, ticked steps and what is already bought", async () => {
  const f = await newFoyer()
  const S = "/semaines/2026-W45"
  const ids: string[] = []
  for (const [nom, cuisine] of [["Plat A", "levantine"], ["Plat B", "turque"]]) {
    ids.push((await call("POST", "/recettes", recette(nom, cuisine), f.jeton)).body.id)
    await call("PUT", `${S}/recettes/${ids.at(-1)}`, { portions: 4 }, f.jeton)
  }
  await call("POST", `${S}/plan`, {}, f.jeton)
  const [lundi, mardi] = [{ jour: 1, moment: "midi" }, { jour: 2, moment: "soir" }]
  const echange = await call("PATCH", `${S}/plan`, { a: lundi, b: mardi }, f.jeton)
  assert.equal(echange.status, 200)
  const servi = (w: any, r: { jour: number; moment: string }) => w.menu.plats.find((p: any) => p.jours.some((j: number, k: number) => j === r.jour && p.repas[k] === r.moment))?.nom
  const voulus = [servi(echange.body, lundi), servi(echange.body, mardi)]
  assert.notEqual(voulus[0], voulus[1])
  await call("PATCH", `${S}/session/1`, { fait: true }, f.jeton)
  const cocher = async (w: any) => {
    for (const c of w.rapport.courses) await call("PUT", `${S}/courses/${encodeURIComponent(c.nom)}`, { coche: true, achat: c.achat }, f.jeton)
  }
  await cocher(echange.body)

  // deux portions de moins : tout est déjà acheté
  await call("PUT", `${S}/recettes/${ids[1]}`, { portions: 3 }, f.jeton)
  const moins = (await call("POST", `${S}/plan`, {}, f.jeton)).body
  assert.equal(moins.inchange, false)
  assert.deepEqual([servi(moins, lundi), servi(moins, mardi)], voulus)
  assert.deepEqual(moins.menu.session.map((e: any) => e.fait), [true, false])
  assert.equal(moins.menu.session[0].par, "Alex")
  assert.ok(moins.cochees.every((c: any) => c.a_jour), JSON.stringify(moins.cochees))

  // davantage : l'échange et la coche tiennent encore, ce qui manque se rachète
  await call("PUT", `${S}/recettes/${ids[1]}`, { portions: 10 }, f.jeton)
  const plus = (await call("POST", `${S}/plan`, {}, f.jeton)).body
  assert.deepEqual([servi(plus, lundi), servi(plus, mardi)], voulus)
  assert.equal(plus.menu.session[0].fait, true)
  assert.ok(plus.cochees.some((c: any) => !c.a_jour))
})

test("two phones validating the same first plan at once both get it", async () => {
  const f = await newFoyer()
  const S = "/semaines/2026-W46"
  const r = (await call("POST", "/recettes", recette("Ensemble", "levantine"), f.jeton)).body
  await call("PUT", `${S}/recettes/${r.id}`, { portions: 4 }, f.jeton)
  const deux = await Promise.all([1, 2].map(() => call("POST", `${S}/plan`, {}, f.jeton)))
  assert.deepEqual(deux.map((x) => x.status), [200, 200])
})

test("replanned on Wednesday, a dish cooked on Sunday is not served later than it keeps, nor its label moved", async () => {
  let maintenant = AVANT()
  const appli = createApp({ now: () => maintenant, db: rawDb, data: loadData(new URL("..", import.meta.url)) })
  const f = await newFoyer()
  const S = "/semaines/2026-W45"
  const req = async (method: string, path: string, body: unknown) =>
    (await appli.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${f.jeton}` }, body: JSON.stringify(body) })).json()
  const [a, c] = [
    (await req("POST", "/recettes", recette("Longue garde", "levantine"))).id,
    (await req("POST", "/recettes", recette("Courte garde", "turque", { congelable: false, frigo_jours: 3 }))).id,
  ]
  await req("PUT", `${S}/recettes/${a}`, { portions: 6 })
  await req("PUT", `${S}/recettes/${c}`, { portions: 4 })
  const plan = await req("POST", `${S}/plan`, {})
  await req("PATCH", `${S}/plan`, { a: { jour: 1, moment: "soir" }, b: { jour: 3, moment: "soir" } })
  for (const n of plan.menu.session.keys()) await req("PATCH", `${S}/session/${n + 1}`, { fait: true })
  // mercredi 4 novembre, 15 h à Paris
  maintenant = new Date("2026-11-04T14:00:00Z")
  await req("PUT", `${S}/recettes/${a}`, { portions: 7 })
  const apres = await req("POST", `${S}/plan`, {})
  assert.equal(apres.inchange, false)
  const court = apres.menu.plats.find((p: any) => p.id === c)
  assert.ok(court.jours.every((j: number) => j <= 3), JSON.stringify(court.jours))
  const limite = (w: any) => w.etiquettes.find((e: any) => e.plat === c).limite
  assert.equal(limite(apres), limite(plan))

  // un plat ajouté mercredi se cuisine mercredi : son étiquette part de là, et ses courses se font encore ce jour
  const neuf = (await req("POST", "/recettes", recette("Ajoutée mercredi", "grecque"))).id
  await req("PUT", `${S}/recettes/${neuf}`, { portions: 1 })
  const complete = await req("POST", `${S}/plan`, {})
  assert.equal(limite(complete), limite(plan))
  assert.equal(complete.etiquettes.find((e: any) => e.plat === neuf).limite, "2026-11-07")
  assert.equal((await req("PUT", `${S}/date-courses`, { date: "2026-11-04" })).erreurs, undefined)
})

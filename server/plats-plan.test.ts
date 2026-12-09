import { test } from "node:test"
import assert from "node:assert/strict"
import { auCatalogue, call, newFoyer, rawDb, recette } from "./fixtures.ts"

const deux = (nom: string) => [
  { texte: `${nom} : préparer la dinde et les tomates`, min: 10 },
  { texte: `${nom} : cuire avec le riz basmati et l'huile d'olive`, min: 20 },
]

test("a dish of the validated plan not started yet is replaced or removed, the rest of the session and its ticks untouched", async () => {
  const f = await newFoyer()
  const ids: Record<string, string> = {}
  for (const [nom, cuisine] of [["Plat A", "levantine"], ["Plat B", "turque"], ["Plat C", "grecque"]]) {
    ids[nom] = (await call("POST", "/recettes", recette(nom, cuisine, { etapes: deux(nom) }), f.jeton)).body.id
  }
  for (const nom of ["Plat A", "Plat B"]) await call("PUT", `/semaines/2026-W45/recettes/${ids[nom]}`, { portions: 4 }, f.jeton)
  const plan = (await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)).body
  const platB = plan.menu.plats.find((p: any) => p.id === ids["Plat B"])
  await call("PATCH", "/semaines/2026-W45/session/1", { fait: true }, f.jeton)
  const plats = (s: string, id: string) => `/semaines/${s}/plan/plats/${id}`

  // B laisse ses repas, ses portions et sa place dans la session à C ; la coche de A reste
  const r = await call("PUT", plats("2026-W45", ids["Plat B"]), { par: ids["Plat C"] }, f.jeton)
  assert.equal(r.status, 200)
  const platC = r.body.menu.plats.find((p: any) => p.id === ids["Plat C"])
  assert.deepEqual([platC.jours, platC.repas, platC.portions, platC.mangeurs], [platB.jours, platB.repas, platB.portions, platB.mangeurs])
  assert.ok(!r.body.menu.plats.some((p: any) => p.id === ids["Plat B"]))
  assert.deepEqual(
    r.body.menu.session.map((e: any) => [e.texte, e.fait]),
    [...deux("Plat A").map((e, i) => [e.texte, i === 0]), ...deux("Plat C").map((e) => [e.texte, false])],
  )
  assert.deepEqual(
    r.body.propositions.map((p: any) => [p.recette.nom, p.portions]),
    [["Plat A", 4], ["Plat B", 0], ["Plat C", 4]],
  )
  assert.ok(r.body.rapport.courses.length > 0)
  // la sélection a suivi : revalider sans rien changer garde la session et la coche
  const re = (await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)).body
  assert.deepEqual([re.inchange, re.menu.session[0].fait], [true, true])

  // commencé, déjà au plan ou absent : refusé en clair
  const commence = await call("PUT", plats("2026-W45", ids["Plat A"]), { par: ids["Plat B"] }, f.jeton)
  assert.deepEqual([commence.status, commence.body.erreurs], [409, ["Plat A est commencée : une de ses étapes est cochée"]])
  const deja = await call("PUT", plats("2026-W45", ids["Plat C"]), { par: ids["Plat A"] }, f.jeton)
  assert.deepEqual([deja.status, deja.body.erreurs], [409, ["Plat A est déjà au plan"]])
  assert.equal((await call("DELETE", plats("2026-W45", ids["Plat B"]), undefined, f.jeton)).status, 409)

  // retiré : ses étapes partent et ses repas restent sans plat
  const retire = await call("DELETE", plats("2026-W45", ids["Plat C"]), undefined, f.jeton)
  assert.equal(retire.status, 200)
  assert.deepEqual(retire.body.menu.plats.map((p: any) => p.id), [ids["Plat A"]])
  assert.deepEqual(retire.body.menu.session.map((e: any) => e.texte), deux("Plat A").map((e) => e.texte))
  for (const [k, jour] of platC.jours.entries()) assert.ok(retire.body.menu.non_couverts.some((n: any) => n.jour === jour && n.moment === platC.repas[k]))
  assert.equal(retire.body.propositions.find((p: any) => p.recette.nom === "Plat C").portions, 0)

  // pas de plan validé
  await call("GET", "/semaines/2026-W46", undefined, f.jeton)
  assert.equal((await call("DELETE", plats("2026-W46", ids["Plat A"]), undefined, f.jeton)).status, 409)
})

test("a dish whose recipe was deleted since the plan was validated can still be replaced or removed", async () => {
  const f = await newFoyer()
  const ids: Record<string, string> = {}
  for (const [nom, cuisine] of [["Plat A", "levantine"], ["Plat B", "turque"], ["Plat C", "grecque"]]) {
    ids[nom] = (await call("POST", "/recettes", recette(nom, cuisine, { etapes: deux(nom) }), f.jeton)).body.id
  }
  for (const nom of ["Plat A", "Plat B"]) await call("PUT", `/semaines/2026-W45/recettes/${ids[nom]}`, { portions: 4 }, f.jeton)
  await call("POST", "/semaines/2026-W45/plan", {}, f.jeton)
  await rawDb.query("delete from recettes where id = any($1)", [[ids["Plat A"], ids["Plat B"]]])
  await auCatalogue(recette("Plat D", "japonaise", { etapes: deux("Plat D") }))

  const alternatives = await call("GET", `/semaines/2026-W45/remplacer/${ids["Plat B"]}`, undefined, f.jeton)
  assert.equal(alternatives.status, 200)
  const r = await call("PUT", `/semaines/2026-W45/plan/plats/${ids["Plat B"]}`, { par: ids["Plat C"] }, f.jeton)
  assert.equal(r.status, 200)
  assert.deepEqual(r.body.menu.plats.map((p: any) => p.nom), ["Plat A", "Plat C"])
  const retire = await call("DELETE", `/semaines/2026-W45/plan/plats/${ids["Plat A"]}`, undefined, f.jeton)
  assert.deepEqual([retire.status, retire.body.menu.plats.map((p: any) => p.nom)], [200, ["Plat C"]])
})

test("a dish cooked on its own evening hands its day to the recipe that replaces it, and revalidating keeps the plan", async () => {
  const f = await newFoyer()
  const [a, b] = await Promise.all(["Soir A", "Soir B"].map(async (nom, k) => (await call("POST", "/recettes", recette(nom, ["levantine", "turque"][k], { etapes: deux(nom) }), f.jeton)).body.id))
  await call("PUT", `/semaines/2026-W46/recettes/${a}`, { portions: 4, jour: 2 }, f.jeton)
  const avant = (await call("POST", "/semaines/2026-W46/plan", {}, f.jeton)).body.menu.plats[0]
  const r = (await call("PUT", `/semaines/2026-W46/plan/plats/${a}`, { par: b }, f.jeton)).body
  const apres = r.menu.plats[0]
  assert.deepEqual([apres.id, apres.jour_cuisson, apres.jours, apres.repas], [b, 2, avant.jours, avant.repas])
  assert.deepEqual(r.propositions.map((p: any) => [p.portions, p.jour]), [[0, 2], [4, 2]])
  assert.equal((await call("POST", "/semaines/2026-W46/plan", {}, f.jeton)).body.inchange, true)
})

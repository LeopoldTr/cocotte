import { test } from "node:test"
import assert from "node:assert/strict"
import { auCatalogue, call, newFoyer, recette } from "./fixtures.ts"

const S = "/semaines/2026-W45"
const noms = (r: any) => r.body.propositions.filter((p: any) => p.portions > 0).map((p: any) => p.recette.nom)

// un foyer d'une personne, dix repas, un seul plat de quatre portions : six repas restent vides
const semaineIncomplete = async () => {
  for (const [i, c] of ["levantine", "turque", "grecque", "indienne"].entries()) await auCatalogue(recette(`Catalogue ${i}`, c))
  const f = await newFoyer()
  const a = (await call("POST", "/recettes", recette("Plat A", "marocaine"), f.jeton)).body.id
  await call("PUT", `${S}/recettes/${a}`, { portions: 4 }, f.jeton)
  return { f, a }
}

test("a dish of a week that lacks meals, or is over budget, still has replacements", async () => {
  const { f, a } = await semaineIncomplete()
  const choix = await call("GET", `${S}/remplacer/${a}`, undefined, f.jeton)
  assert.deepEqual([choix.status, choix.body.length], [200, 3])
  await call("PUT", "/foyer/reglages", { budget_max: 1 }, f.jeton)
  assert.ok((await call("GET", `${S}/remplacer/${a}`, undefined, f.jeton)).body.length > 0)
})

test("an empty meal of the validated plan is filled from its day, kept by a new plan and undone by removing the dish", async () => {
  const { f, a } = await semaineIncomplete()
  const plan = (await call("POST", `${S}/plan`, {}, f.jeton)).body
  await call("PATCH", `${S}/session/1`, { fait: true }, f.jeton)
  const vide = plan.menu.non_couverts.at(-1)
  const url = `${S}/plan/repas/${vide.jour}/${vide.moment}`

  const propositions = await call("GET", url, undefined, f.jeton)
  assert.deepEqual([propositions.status, propositions.body.length], [200, 3])
  assert.ok(propositions.body.every((x: any) => x.id !== a))
  const par = propositions.body[0]
  const r = await call("POST", url, { par: par.id }, f.jeton)
  assert.equal(r.status, 200)
  const plat = r.body.menu.plats.find((p: any) => p.id === par.id)
  assert.deepEqual([plat.jours, plat.repas, plat.portions, plat.mangeurs], [[vide.jour], [vide.moment], 1, [vide.mangeurs]])
  assert.equal(r.body.menu.non_couverts.length, plan.menu.non_couverts.length - 1)
  assert.deepEqual(noms(r), ["Plat A", par.nom])
  assert.equal(r.body.menu.session[0].fait, true)

  // le même repas ne se remplit pas deux fois ; revalider ne change rien
  assert.equal((await call("POST", url, { par: propositions.body[1].id }, f.jeton)).status, 409)
  assert.equal((await call("POST", `${S}/plan`, {}, f.jeton)).body.inchange, true)
  // des portions de plus ailleurs : le plat reste au repas pour lequel on l'a choisi
  await call("PUT", `${S}/recettes/${a}`, { portions: 5 }, f.jeton)
  const refait = (await call("POST", `${S}/plan`, {}, f.jeton)).body.menu.plats.find((p: any) => p.id === par.id)
  assert.deepEqual([refait.jours, refait.repas], [[vide.jour], [vide.moment]])

  const retire = await call("DELETE", `${S}/plan/plats/${par.id}`, undefined, f.jeton)
  assert.equal(retire.status, 200)
  assert.ok(retire.body.menu.non_couverts.some((n: any) => n.jour === vide.jour && n.moment === vide.moment))
  assert.deepEqual(noms(retire), ["Plat A"])
})

test("a recipe someone at that meal is allergic to neither is proposed nor accepted", async () => {
  const { f } = await semaineIncomplete()
  const noix = (await call("POST", "/recettes", recette("Plat aux noix", "française", { ingredients: [{ nom: "noix", qte: 200, unite: "g" }, { nom: "riz basmati", qte: 320, unite: "g" }] }), f.jeton)).body.id
  assert.ok(noix)
  const plan = (await call("POST", `${S}/plan`, {}, f.jeton)).body
  const { jour, moment } = plan.menu.non_couverts[0]
  await call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes: ["fruits_a_coque"] } }, f.jeton)
  const url = `${S}/plan/repas/${jour}/${moment}`
  assert.ok(!(await call("GET", url, undefined, f.jeton)).body.some((x: any) => x.id === noix))
  assert.equal((await call("POST", url, { par: noix }, f.jeton)).status, 400)
  assert.equal((await call("GET", `${S}/plan/repas/9/midi`, undefined, f.jeton)).status, 404)
})

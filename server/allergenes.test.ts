import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { app, auCatalogue, call, newFoyer, rawDb, recette, repas } from "./fixtures.ts"

// Un allergène écrit dans un texte de la recette, sans l'ingrédient : bloqué sur chaque chemin qui mène à la semaine
const MOT = "cacahuètes grillées"
const etape = (texte: string) => [{ texte: `Cuire : filet de dinde, riz basmati, tomates, huile d'olive${texte}`, min: 30 }]
const CHAMPS: [string, string, (nom: string) => ReturnType<typeof recette>][] = [
  ["le nom", "dans le nom", (nom) => recette(`${nom} aux ${MOT}`, "turque")],
  ["la description", "dans la description", (nom) => recette(nom, "turque", { description: `Riz parfumé, ${MOT}` })],
  ["une étape", "à l'étape 1", (nom) => recette(nom, "turque", { etapes: etape(`. Parsemer de ${MOT}`) })],
  ["le jour J", "dans le jour J", (nom) => recette(nom, "turque", { jour_j: `Réchauffer, ajouter les ${MOT}` })],
  ["le rangement", "dans le rangement", (nom) => recette(nom, "turque", { rangement: `Garder les ${MOT} à part` })],
]
const S = "2026-W43"

const connecter = async (jeton: string) => {
  const client = new Client({ name: "test", version: "1.0.0" })
  await client.connect(new StreamableHTTPClientTransport(new URL("http://test/mcp"), { requestInit: { headers: { authorization: `Bearer ${jeton}` } }, fetch: async (url, init) => app.request(String(url), init) }))
  const outil = async (name: string, args: object) => {
    const r = await client.callTool({ name, arguments: { semaine: S, ...args } })
    return { texte: (r.content as { text: string }[]).map((c) => c.text).join("\n"), refuse: r.isError === true }
  }
  return { outil, fermer: () => client.close() }
}
const foyerAvec = async (allergenes: string[]) => {
  const f = await newFoyer("Famille Test", "Lina")
  await call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes, repas: repas(4) } }, f.jeton)
  return f
}
const declarer = (f: { membre: { id: string }; jeton: string }, allergenes: string[]) => call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes } }, f.jeton)
const allergies = (erreurs: { code: string; texte: string }[]) => erreurs.filter((e) => e.code === "allergene").map((e) => e.texte)
const choisir = (f: { jeton: string }, id: string) => call("PUT", `/semaines/${S}/recettes/${id}`, { portions: 4 }, f.jeton)
const planifier = (f: { jeton: string }) => call("POST", `/semaines/${S}/plan`, {}, f.jeton)

for (const [champ, ou, ecrire] of CHAMPS) {
  test(`an allergen written only in ${champ} is refused by the assistant's check and add, and never preselected`, async () => {
    const f = await foyerAvec(["arachides"])
    const { outil, fermer } = await connecter(f.jeton)
    const r = ecrire("Dinde sautée")
    const verif = await outil("verifier_recettes", { recettes: [r] })
    assert.match(verif.texte, new RegExp(`\\[allergene\\] arachides : « cacahuètes » ${ou}`))
    assert.equal((await outil("ajouter_recettes", {})).refuse, true)
    const mixte = await outil("ajouter_recettes", { recettes: [r, recette("Dinde au riz", "turque")] })
    assert.match(mixte.texte, /1 écartée/)
    const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
    assert.deepEqual(week.propositions.map((p: any) => p.recette.nom), ["Dinde au riz"])
    await fermer()
  })

  test(`an allergen written only in ${champ} blocks the preview and the plan, for the app and the assistant, and shows on the card and the page`, async () => {
    const f = await foyerAvec(["arachides"])
    const { body: r } = await call("POST", "/recettes", ecrire("Dinde sautée"), f.jeton)
    assert.deepEqual(r.etiquettes.allergenes, ["arachides"])
    const { body: week } = await choisir(f, r.id)
    const [erreur] = allergies(week.apercu.erreurs)
    assert.match(erreur, new RegExp(`arachides : « cacahuètes » ${ou}.*Lina`))
    assert.equal(week.apercu.controles.find((c: any) => c.cle === "allergenes").ok, false)
    assert.match(week.propositions[0].alertes.join(), /allergie de Lina : arachides \(« cacahuètes »/)
    // la bande « Lina est allergique » : le plat à retirer, et le mot avec sa place
    assert.deepEqual(week.apercu.allergies.map((a: any) => [a.ok, a.plat, a.titre]), [[false, r.id, "Lina est allergique aux arachides"]])
    assert.match(week.apercu.allergies[0].detail, new RegExp(`cacahuètes » ${ou}`))
    assert.equal((await planifier(f)).status, 409)
    const { outil, fermer } = await connecter(f.jeton)
    const plan = await outil("planifier_semaine", {})
    assert.equal(plan.refuse, true)
    assert.match(plan.texte, /cacahuètes/)
    await fermer()
  })

  test(`a shared recipe with an allergen written only in ${champ} is neither proposed, offered as a replacement nor shown to discover`, async () => {
    await rawDb.query("delete from catalogue_meta")
    const f = await foyerAvec(["arachides"])
    await auCatalogue(ecrire("Dinde partagée"))
    assert.deepEqual((await call("GET", "/decouvrir", undefined, f.jeton)).body, [])
    assert.equal((await call("POST", `/semaines/${S}/proposer`, {}, f.jeton)).status, 422)
    const complete = await call("POST", `/semaines/${S}/completer`, {}, f.jeton)
    assert.equal(complete.status, 422)
    assert.match(complete.body.erreurs.join(), /aucune recette ne convient au foyer \(allergies/)
    assert.deepEqual((await call("GET", `/semaines/${S}`, undefined, f.jeton)).body.propositions, [])
    const { body: sure } = await call("POST", "/recettes", recette("Dinde sûre", "turque"), f.jeton)
    await choisir(f, sure.id)
    assert.deepEqual((await call("GET", `/semaines/${S}/remplacer/${sure.id}`, undefined, f.jeton)).body, [])
  })

  test(`an allergy declared after the week was validated shows the allergen written in ${champ}, and the plan is refused`, async () => {
    const f = await foyerAvec([])
    const { body: r } = await call("POST", "/recettes", ecrire("Dinde sautée"), f.jeton)
    await choisir(f, r.id)
    assert.equal((await planifier(f)).status, 200)
    await declarer(f, ["arachides"])
    const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
    assert.match(allergies(week.rapport.errors).join(), /« cacahuètes »/)
    assert.match(allergies(week.apercu.erreurs).join(), /« cacahuètes »/)
    assert.equal(week.foyer_change, true)
    assert.equal((await planifier(f)).status, 409)
  })
}

test("a person with the allergy added after the week was validated blocks it too", async () => {
  const f = await foyerAvec([])
  const { body: r } = await call("POST", "/recettes", CHAMPS[1][2]("Dinde sautée"), f.jeton)
  await choisir(f, r.id)
  await planifier(f)
  const { body: sam } = await call("POST", "/membres", { nom: "Sam", profil: { allergenes: ["arachides"], repas: repas(4) } }, f.jeton)
  assert.ok(sam)
  const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
  assert.match(allergies(week.rapport.errors).join(), /« cacahuètes ».*Sam/)
  assert.equal((await planifier(f)).status, 409)
})

test("a recipe edited to name the allergen, from the household or the shared catalogue, blocks its week", async () => {
  await rawDb.query("delete from catalogue_meta")
  const f = await foyerAvec(["arachides"])
  const { id } = await auCatalogue(recette("Dinde partagée", "turque"))
  await choisir(f, id)
  assert.equal((await planifier(f)).status, 200)
  const avec = recette("Dinde partagée", "turque", { rangement: `Garder les ${MOT} à part` })
  // la recette du catalogue modifiée devient la copie du foyer, qui prend sa place dans la semaine
  const { body: copie } = await call("PUT", `/recettes/${id}`, avec, f.jeton)
  assert.notEqual(copie.id, id)
  const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
  assert.match(allergies(week.apercu.erreurs).join(), /« cacahuètes » dans le rangement/)
  assert.equal((await planifier(f)).status, 409)
  assert.equal((await call("PUT", `/recettes/${copie.id}`, recette("Dinde partagée", "turque"), f.jeton)).status, 200)
  assert.equal((await planifier(f)).status, 200)
})

test("a dish of the validated plan cannot be replaced by a recipe that only names the allergen in its description", async () => {
  const f = await foyerAvec(["arachides"])
  const { body: sure } = await call("POST", "/recettes", recette("Dinde sûre", "turque"), f.jeton)
  const { body: autre } = await call("POST", "/recettes", CHAMPS[1][2]("Dinde sautée"), f.jeton)
  await choisir(f, sure.id)
  await planifier(f)
  const r = await call("PUT", `/semaines/${S}/plan/plats/${sure.id}`, { par: autre.id }, f.jeton)
  assert.equal(r.status, 400)
  assert.match(r.body.erreurs.join(), /« cacahuètes » dans la description/)
})

test("a week validated before this check, its plan stored without descriptions, is checked when read and when validated again", async () => {
  const f = await foyerAvec([])
  const { body: r } = await call("POST", "/recettes", CHAMPS[1][2]("Dinde sautée"), f.jeton)
  await choisir(f, r.id)
  await planifier(f)
  await declarer(f, ["arachides"])
  // comme un plan d'avant : ni description, ni signature qui dirait que le foyer a changé
  await rawDb.query("update semaines set menu = (menu - 'signature') || jsonb_build_object('plats', (select jsonb_agg(p - 'description') from jsonb_array_elements(menu->'plats') p)) where foyer_id = $1", [f.foyer.id])
  const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
  assert.match(allergies(week.rapport.errors).join(), /« cacahuètes » dans la description/)
  const plan = await planifier(f)
  assert.equal(plan.status, 409)
  assert.match(plan.body.erreurs.join(), /« cacahuètes »/)
})

test("the message is in the reader's language and says which word, where and what to do", async () => {
  const f = await foyerAvec(["arachides"])
  const { body: r } = await call("POST", "/recettes", CHAMPS[4][2]("Dinde sautée"), f.jeton)
  await choisir(f, r.id)
  const res = await app.request(`/semaines/${S}`, { headers: { authorization: `Bearer ${f.jeton}`, "accept-language": "en" } })
  assert.deepEqual(allergies(((await res.json()) as any).apercu.erreurs), [
    "peanuts: “cacahuètes” in the storage notes (Dinde sautée), Lina. Leave this recipe out, or fix it: remove the food, not just the word; if it is something else, write its full name",
  ])
})

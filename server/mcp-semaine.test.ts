import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { semaineCible } from "../bc/calendrier.ts"
import { AVANT, app, call, newFoyer, recette, repas } from "./fixtures.ts"

const connecter = async (jeton: string) => {
  const client = new Client({ name: "test", version: "1.0.0" })
  await client.connect(new StreamableHTTPClientTransport(new URL("http://test/mcp"), { requestInit: { headers: { authorization: `Bearer ${jeton}` } }, fetch: async (url, init) => app.request(String(url), init) }))
  return client
}
const texte = (r: Awaited<ReturnType<Client["callTool"]>>) => (r.content as { text: string }[]).map((c) => c.text).join("\n")

// un foyer avec deux idées dans la semaine, la première choisie
async function semaine(sem: string) {
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(4) } }, f.jeton)
  const [a, b] = await Promise.all(["Dinde A", "Dinde B"].map(async (nom) => (await call("POST", "/recettes", recette(nom, "turque"), f.jeton)).body))
  await call("PUT", `/semaines/${sem}/recettes/${a.id}`, { portions: 4 }, f.jeton)
  await call("PUT", `/semaines/${sem}/recettes/${b.id}`, { portions: 0 }, f.jeton)
  const client = await connecter(f.jeton)
  const outil = (name: string, args: object = {}) => client.callTool({ name, arguments: { semaine: sem, ...args } })
  const get = async () => (await call("GET", `/semaines/${sem}`, undefined, f.jeton)).body
  return { f, client, outil, get }
}

test("voir_semaine shows the ideas, the target and the live preview", async () => {
  const { client, outil } = await semaine("2026-W50")
  const vue = texte(await outil("voir_semaine"))
  assert.match(vue, /Semaine 2026-W50 : menu pas encore validé ; 4 portions choisies sur un objectif de \d+/)
  assert.match(vue, /- Dinde A \[\w{8}\] : 4 portions/)
  assert.match(vue, /- Dinde B \[\w{8}\] : pas choisie/)
  assert.match(vue, /Aperçu : [\d.]+ € pour un budget de \d+ € ; \d+ repas couverts sur \d+/)
  await client.close()
})

test("choisir_recettes sets portions by name, 0 unchooses, an unknown name changes nothing and lists the ideas", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  const r = await outil("choisir_recettes", { choix: [{ nom: "dinde b", portions: 4 }, { nom: "Dinde A", portions: 0 }] })
  assert.equal(r.isError, undefined)
  assert.match(texte(r), /- Dinde A \[\w{8}\] : pas choisie/)
  assert.match(texte(r), /- Dinde B \[\w{8}\] : 4 portions/)
  assert.deepEqual((await get()).propositions.map((p: any) => [p.recette.nom, p.portions]), [["Dinde A", 0], ["Dinde B", 4]])

  const inconnu = await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 8 }, { nom: "Licorne", portions: 4 }] })
  assert.equal(inconnu.isError, true)
  assert.match(texte(inconnu), /Pas dans les idées de la semaine : Licorne\. Idées disponibles : Dinde A \[\w{8}\], Dinde B \[\w{8}\]\./)
  assert.equal((await get()).propositions[0].portions, 0)
  await client.close()
})

test("ecarter_recettes removes the idea and keeps the reason for the next brief", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  const r = await outil("ecarter_recettes", { noms: ["Dinde A"], raison: "trop sec" })
  assert.match(texte(r), /Écartées de la semaine : Dinde A\./)
  const week = await get()
  assert.deepEqual(week.propositions.map((p: any) => p.recette.nom), ["Dinde B"])
  assert.deepEqual(week.ecartees, [{ nom: "Dinde A", raison: "trop sec" }])
  const absente = await outil("ecarter_recettes", { noms: ["Dinde A"] })
  assert.equal(absente.isError, true)
  assert.match(texte(absente), /Pas dans les idées de la semaine : Dinde A\. Idées disponibles : Dinde B \[\w{8}\]\./)
  await client.close()
})

test("planifier_semaine replans a validated week after the choice changed: the stored menu follows, a new dish starts unticked", async () => {
  const { f, client, outil, get } = await semaine("2026-W50")
  assert.match(texte(await outil("planifier_semaine")), /Plan validé/)
  assert.deepEqual((await get()).menu.plats.map((p: any) => p.nom), ["Dinde A"])
  await call("PATCH", "/semaines/2026-W50/session/1", { fait: true }, f.jeton)
  assert.equal((await get()).menu.session[0].fait, true)

  // même sélection : rien n'est touché, l'étape cochée reste
  assert.match(texte(await outil("planifier_semaine")), /Plan inchangé/)
  assert.equal((await get()).menu.session[0].fait, true)

  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 0 }, { nom: "Dinde B", portions: 4 }] })
  assert.deepEqual((await get()).menu.plats.map((p: any) => p.nom), ["Dinde A"])
  const refait = await outil("planifier_semaine")
  assert.match(texte(refait), /Plan recalculé : .*étapes déjà cochées .*conservés/)
  assert.match(texte(refait), /menu validé/)
  const menu = (await get()).menu
  assert.deepEqual(menu.plats.map((p: any) => p.nom), ["Dinde B"])
  assert.equal(menu.session[0].fait, false)
  await client.close()
})

test("voir_semaine tells to buy in several goes an ingredient cooked on evenings further apart than it keeps, and sets apart what shopping comes after", async () => {
  const { client, outil, get, f } = await semaine("2026-W50")
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 4, jour: "lundi" }, { nom: "Dinde B", portions: 4, jour: "dimanche" }] })
  assert.equal((await outil("planifier_semaine")).isError, undefined)
  const dinde = (await get()).rapport.courses.find((c: any) => c.nom === "filet de dinde")
  assert.deepEqual([dinde.premiere_cuisson, dinde.derniere_cuisson, dinde.achats.length, dinde.acheter_des], ["2026-12-07", "2026-12-13", 2, dinde.achats[0]])
  assert.match(texte(await outil("voir_semaine")), new RegExp(`- filet de dinde \\(à acheter en 2 fois : dès le ${dinde.achats[0]}, puis dès le ${dinde.achats[1]}\\)`))
  await call("PUT", "/semaines/2026-W50/date-courses", { date: "2026-12-10" }, f.jeton)
  const apres = texte(await outil("voir_semaine"))
  assert.match(apres, /Déjà cuisinés avant les courses du 2026-12-10 : à acheter pour leurs cuissons suivantes, ou avancer les courses :\n- filet de dinde \(cuisiné le 2026-12-07 : avant ces courses\)/)
  await client.close()
})

test("planifier_semaine refuses like the app when no recipe is chosen", async () => {
  const { client, outil } = await semaine("2026-W50")
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 0 }] })
  const r = await outil("planifier_semaine")
  assert.equal(r.isError, true)
  assert.match(texte(r), /aucune recette choisie pour cette semaine/)
  await client.close()
})

test("voir_semaine of a validated week tells what to buy later and the use-by dates read too short, like the shopping list", async () => {
  const { client, outil, get, f } = await semaine("2026-W50")
  await outil("planifier_semaine")
  const vue = texte(await outil("voir_semaine"))
  const dinde = (await get()).rapport.courses.find((c: any) => c.nom === "filet de dinde")
  assert.match(vue, /Courses prévues le 2026-09-01 ; à acheter plus tard, elles ne tiendraient pas jusqu'au jour où elles sont cuisinées :/)
  assert.match(vue, new RegExp(`- filet de dinde \\(dès le ${dinde.acheter_des}\\)`))
  assert.doesNotMatch(vue, /riz basmati \(dès/)
  await call("PUT", "/semaines/2026-W50/date-courses", { date: dinde.premiere_cuisson }, f.jeton)
  await call("PUT", "/semaines/2026-W50/courses/filet%20de%20dinde", { coche: true, peremption: "2026-01-01" }, f.jeton)
  const apres = texte(await outil("voir_semaine"))
  assert.match(apres, new RegExp(`Courses prévues le ${dinde.premiere_cuisson} : tout se garde`))
  assert.match(apres, /Date de péremption lue avant le jour où l'article est cuisiné :\n- filet de dinde \(2026-01-01\)/)
  await client.close()
})

test("without a week the four tools target the week the app targets, validated or not", async () => {
  const sem = semaineCible(AVANT(), 1)
  const { client, get } = await semaine(sem)
  const outil = (name: string, args: Record<string, unknown> = {}) => client.callTool({ name, arguments: args })
  assert.match(texte(await outil("planifier_semaine")), new RegExp(`Semaine ${sem} : menu validé`))
  assert.deepEqual((await get()).menu.plats.map((p: any) => p.nom), ["Dinde A"])
  assert.match(texte(await outil("voir_semaine")), new RegExp(`Semaine ${sem} : menu validé`))
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 0 }, { nom: "Dinde B", portions: 4 }] })
  assert.match(texte(await outil("planifier_semaine")), /Plan recalculé/)
  assert.deepEqual((await get()).menu.plats.map((p: any) => p.nom), ["Dinde B"])
  assert.match(texte(await outil("ecarter_recettes", { noms: ["Dinde A"] })), new RegExp(`Semaine ${sem} :`))
  await client.close()
})

test("two ideas with the same name are refused when named, and told apart by the identifier voir_semaine shows", async () => {
  const { f, client, outil, get } = await semaine("2026-W50")
  const double = (await call("POST", "/recettes", recette("Dinde A", "turque", { frigo_jours: 3 }), f.jeton)).body
  await call("PUT", `/semaines/2026-W50/recettes/${double.id}`, { portions: 0 }, f.jeton)
  const ambigu = await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 8 }] })
  assert.equal(ambigu.isError, true)
  assert.match(texte(ambigu), /Plusieurs idées portent ce nom : Dinde A \[\w{8}\], Dinde A \[\w{8}\]/)
  assert.deepEqual((await get()).propositions.map((p: any) => p.portions), [4, 0, 0])
  const id = texte(await outil("voir_semaine")).match(/Dinde A (\[\w{8}\]) : pas choisie/)?.[1] ?? ""
  await outil("choisir_recettes", { choix: [{ nom: id, portions: 8 }] })
  assert.deepEqual((await get()).propositions.map((p: any) => p.portions), [4, 0, 8])
  await client.close()
})

test("the same idea named twice is handled once, with no partial write", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  const r = await outil("ecarter_recettes", { noms: ["Dinde B", "dinde b"] })
  assert.equal(r.isError, undefined)
  assert.match(texte(r), /Écartées de la semaine : Dinde B\./)
  assert.deepEqual((await get()).ecartees.map((e: any) => e.nom), ["Dinde B"])
  const c = await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 4 }, { nom: "dinde a", portions: 8 }] })
  assert.match(texte(c), /1 recette mise à jour/)
  assert.equal((await get()).propositions[0].portions, 8)
  await client.close()
})

test("an idea is designated by its identifier with or without brackets, or by the full label voir_semaine shows", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  const [, id] = texte(await outil("voir_semaine")).match(/Dinde B \[(\w{8})\]/) ?? []
  for (const [n, portions] of [[id, 8], [`[${id}]`, 12], [`Dinde B [${id}]`, 16]] as const) {
    const r = await outil("choisir_recettes", { choix: [{ nom: n, portions }] })
    assert.equal(r.isError, undefined, texte(r))
    assert.equal((await get()).propositions[1].portions, portions)
  }
  await client.close()
})

test("choisir_recettes sets the evening a recipe is cooked by weekday, voir_semaine shows it, a missing day keeps it and null puts it back in the session", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  const r = await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 4, jour: "mercredi" }] })
  assert.match(texte(r), /- Dinde A \[\w{8}\] : 4 portions, cuisinée mercredi soir/)
  // gardé en jour de la semaine : mercredi est le 3
  assert.equal((await get()).propositions[0].jour, 3)
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 6 }] })
  assert.deepEqual([(await get()).propositions[0].portions, (await get()).propositions[0].jour], [6, 3])
  assert.match(texte(await outil("voir_semaine")), /Dinde A \[\w{8}\] : 6 portions, cuisinée mercredi soir/)
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 6, jour: null }] })
  assert.equal((await get()).propositions[0].jour, null)
  assert.equal((await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 6, jour: "lundi soir" }] })).isError, true)
  await client.close()
})

test("voir_semaine and the app's preview name an evening nobody has dinner at home, without blocking", async () => {
  const { client, outil, get } = await semaine("2026-W50")
  await outil("choisir_recettes", { choix: [{ nom: "Dinde A", portions: 4, jour: "dimanche" }] })
  assert.match(texte(await outil("voir_semaine")), /Soirs de cuisson à revoir \(sans bloquer\) :\n- Dinde A : cuisinée dimanche soir, mais personne ne dîne à la maison ce soir-là/)
  const w = await get()
  assert.deepEqual([w.apercu.erreurs, w.apercu.alertes.map((e: any) => [e.code, e.bloquante])], [[], [["soir", false]]])
  await client.close()
})

test("planifier_semaine refuses a plan with blocking errors, as the app does, and lists them", async () => {
  const { f, client, outil, get } = await semaine("2026-W50")
  await call("PUT", "/moi/preferences", { exclus: ["riz basmati"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  const r = await outil("planifier_semaine")
  assert.equal(r.isError, true)
  assert.match(texte(r), /riz basmati/)
  assert.equal((await get()).menu, null)
  await client.close()
})

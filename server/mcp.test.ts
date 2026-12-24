import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { decalerSemaine, semaineCible } from "../bc/calendrier.ts"
import type { Probleme } from "../bc/problemes.ts"
import { AVANT, app, call, newFoyer, recette, repas } from "./fixtures.ts"

// un vrai client MCP, branché sur l'API de test au lieu du réseau
const connecter = async (jeton: string, api: { request: typeof app.request } = app) => {
  const client = new Client({ name: "test", version: "1.0.0" })
  const transport = new StreamableHTTPClientTransport(new URL("http://test/mcp"), {
    requestInit: { headers: { authorization: `Bearer ${jeton}` } },
    fetch: async (url, init) => api.request(String(url), init),
  })
  await client.connect(transport)
  return client
}
const texte = (r: Awaited<ReturnType<Client["callTool"]>>) => (r.content as { text: string }[]).map((c) => c.text).join("\n")

test("an assistant reads the brief, gets the check's findings, then adds the week's ideas", async () => {
  const f = await newFoyer()
  await call("PUT", "/moi/preferences", { exclus: ["coriandre"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  await call("PUT", `/membres/${f.membre.id}`, { profil: { sans_porc: true, repas: repas(4) } }, f.jeton)
  const client = await connecter(f.jeton)
  assert.deepEqual((await client.listTools()).tools.map((t) => t.name).sort(), ["ajouter_recettes", "brief_semaine", "chercher_ingredient", "choisir_recettes", "ecarter_recettes", "modifier_sejour", "planifier_semaine", "prevoir_sejour", "verifier_recettes", "voir_sejours", "voir_semaine"])

  const brief = texte(await client.callTool({ name: "brief_semaine", arguments: { semaine: "2026-W43", nombre: 2, consigne: "un curry" } }))
  assert.match(brief, /Semaine 2026-W43 : rédige 2 recettes/)
  assert.match(brief, /# Consignes de rédaction/)
  assert.match(brief, /Alex : sans porc ; ne mange pas coriandre/)
  assert.match(brief, /prioritaire sur le reste : un curry/)

  assert.match(texte(await client.callTool({ name: "chercher_ingredient", arguments: { terme: "dinde" } })), /- filet de dinde \(g, /)

  const fausse = recette("Mystère", "française", { ingredients: [{ nom: "poudre de licorne", qte: 10, unite: "g" }] })
  const verif = await client.callTool({ name: "verifier_recettes", arguments: { semaine: "2026-W43", recettes: [fausse] } })
  assert.match(texte(verif), /« poudre de licorne » absent du catalogue/)
  assert.equal((await call("GET", "/semaines/2026-W43", undefined, f.jeton)).body.propositions.length, 0)

  const ajout = await client.callTool({ name: "ajouter_recettes", arguments: { semaine: "2026-W43", recettes: [recette("Dinde MCP", "turque"), fausse] } })
  assert.equal(ajout.isError, undefined)
  assert.match(texte(ajout), /Ajoutées à la semaine 2026-W43 : Dinde MCP\./)
  assert.match(texte(ajout), /1 écartée\./)
  const week = (await call("GET", "/semaines/2026-W43", undefined, f.jeton)).body
  assert.deepEqual(week.propositions.map((p: any) => p.recette.nom), ["Dinde MCP"])

  const rien = await client.callTool({ name: "ajouter_recettes", arguments: { semaine: "2026-W43", recettes: [fausse] } })
  assert.equal(rien.isError, true)
  assert.match(texte(rien), /Aucune recette ajoutée/)
  await client.close()
})

test("the server keeps checked recipes as a draft: the assistant sends back only the one it fixes, then adds them without sending them again", async () => {
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(4) } }, f.jeton)
  const client = await connecter(f.jeton)
  const outil = async (name: string, args: object) => client.callTool({ name, arguments: { semaine: "2026-W44", ...args } })
  const fautive = recette("Dinde B", "turque", { ingredients: [{ nom: "poudre de licorne", qte: 10, unite: "g" }] })

  const premier = texte(await outil("verifier_recettes", { recettes: [recette("Dinde A", "turque"), fautive] }))
  assert.match(premier, /Dinde B : .*« poudre de licorne » absent du catalogue/)
  assert.match(premier, /Brouillon de la semaine : Dinde A, Dinde B\./)
  const corrige = texte(await outil("verifier_recettes", { recettes: [recette("Dinde B", "turque")] }))
  assert.doesNotMatch(corrige, /licorne/)
  assert.match(corrige, /Brouillon de la semaine : Dinde A, Dinde B\./)
  assert.match(texte(await outil("verifier_recettes", { recettes: [recette("Dinde C", "turque")], retirer: ["dinde c"] })), /Brouillon de la semaine : Dinde A, Dinde B, Dinde C\./)
  assert.match(texte(await outil("verifier_recettes", { retirer: ["dinde c"] })), /Brouillon de la semaine : Dinde A, Dinde B\./)
  assert.equal((await call("GET", "/semaines/2026-W44", undefined, f.jeton)).body.propositions.length, 0)

  assert.match(texte(await outil("ajouter_recettes", { noms: ["Dinde Z"] })), /Pas dans le brouillon : Dinde Z\./)
  assert.match(texte(await outil("ajouter_recettes", {})), /Ajoutées à la semaine 2026-W44 : Dinde A, Dinde B\./)
  assert.deepEqual((await call("GET", "/semaines/2026-W44", undefined, f.jeton)).body.propositions.map((p: any) => p.recette.nom).sort(), ["Dinde A", "Dinde B"])
  const vide = await outil("verifier_recettes", {})
  assert.equal(vide.isError, true)
  assert.match(texte(vide), /brouillon de la semaine est vide/)

  // une recette écartée à l'ajout reste au brouillon pour être corrigée ; un nouveau brief vide le brouillon
  await outil("verifier_recettes", { recettes: [{ ...fautive, nom: "Dinde D" }] })
  assert.equal((await outil("ajouter_recettes", {})).isError, true)
  assert.match(texte(await outil("verifier_recettes", {})), /Brouillon de la semaine : Dinde D\./)
  await outil("brief_semaine", {})
  assert.match(texte(await outil("ajouter_recettes", {})), /brouillon de la semaine est vide/)

  // le brouillon est celui du membre : l'assistant d'un autre membre du foyer ne le voit pas
  await outil("verifier_recettes", { recettes: [recette("Dinde E", "turque")] })
  const autre = await connecter((await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Sam" })).body.jeton)
  assert.match(texte(await autre.callTool({ name: "verifier_recettes", arguments: { semaine: "2026-W44" } })), /brouillon de la semaine est vide/)
  await autre.close()
  await client.close()
})

test("the MCP endpoint needs a member's token", async () => {
  const res = await app.request("/mcp", { method: "POST", headers: { "content-type": "application/json", accept: "application/json, text/event-stream" }, body: "{}" })
  assert.equal(res.status, 401)
})

test("without a week the assistant works on the one the app prepares, and adding the same recipe twice keeps one", async () => {
  const f = await newFoyer()
  const client = await connecter(f.jeton)
  const semaine = semaineCible(AVANT(), 1)
  assert.match(texte(await client.callTool({ name: "brief_semaine", arguments: {} })), new RegExp(`Semaine ${semaine} :`))
  await client.callTool({ name: "ajouter_recettes", arguments: { recettes: [recette("Dinde A", "turque"), recette("dinde a", "turque")] } })
  const encore = await client.callTool({ name: "ajouter_recettes", arguments: { recettes: [recette("Dinde A", "turque")] } })
  assert.match(texte(encore), /déjà dans la semaine/)
  const partiel = await client.callTool({ name: "ajouter_recettes", arguments: { recettes: [recette("Dinde A", "turque"), recette("Dinde B", "turque")] } })
  assert.match(texte(partiel), /Ajoutées à la semaine .* : Dinde B\.[\s\S]*- Dinde A : déjà dans la semaine/)
  assert.deepEqual((await call("GET", `/semaines/${semaine}`, undefined, f.jeton)).body.propositions.map((p: any) => p.recette.nom), ["Dinde A", "Dinde B"])
  await client.close()
})

test("an assistant tags its recipes with envies, which rank them like strongly matching ones", async () => {
  const f = await newFoyer()
  const client = await connecter(f.jeton)
  const semaine = semaineCible(AVANT(), 1)
  const [frais, riche] = [recette("Taboulé MCP", "levantine", { froid: true }), recette("Gratin MCP", "française")]
  const hors = await client.callTool({ name: "ajouter_recettes", arguments: { recettes: [{ ...frais, envies: ["inconnue"] }] } })
  assert.equal(hors.isError, true)
  const ajout = await client.callTool({ name: "ajouter_recettes", arguments: { recettes: [{ ...frais, envies: ["frais_leger", "estival"] }, { ...riche, envies: ["gourmand"] }, recette("Sans étiquette", "turque")] } })
  assert.equal(ajout.isError, undefined)
  const { propositions } = (await call("GET", `/semaines/${semaine}`, undefined, f.jeton)).body
  const id = (nom: string) => propositions.find((p: any) => p.recette.nom === nom).recette.id
  assert.equal(propositions.find((p: any) => p.recette.nom === "Taboulé MCP").recette.envies, undefined, "les envies ne sont pas dans la recette")
  const { recettes } = (await call("GET", "/envies", undefined, f.jeton)).body
  assert.deepEqual([recettes[id("Taboulé MCP")].frais_leger, recettes[id("Gratin MCP")].frais_leger], [1, 0])
  assert.deepEqual([recettes[id("Taboulé MCP")].gourmand, recettes[id("Gratin MCP")].gourmand], [0, 1])
  assert.equal(recettes[id("Sans étiquette")], undefined)
  await client.close()
})

test("the stateless endpoint refuses to open a listening stream", async () => {
  const f = await newFoyer()
  const res = await app.request("/mcp", { method: "GET", headers: { accept: "text/event-stream", authorization: `Bearer ${f.jeton}` } })
  assert.equal(res.status, 405)
})

const brief = async (client: Awaited<ReturnType<typeof connecter>>, args: Record<string, unknown>) => texte(await client.callTool({ name: "brief_semaine", arguments: args }))
const ajouter = (client: Awaited<ReturnType<typeof connecter>>, semaine: string | undefined, recettes: object[]) => client.callTool({ name: "ajouter_recettes", arguments: { semaine, recettes } as Record<string, unknown> })
const portions = (w: any) => Object.fromEntries(w.propositions.map((p: any) => [p.recette.nom, p.portions]))
const semaineDuFoyer = async (semaine: string, jeton: string) => (await call("GET", `/semaines/${semaine}`, undefined, jeton)).body

test("the first batch added arrives chosen within the budget, later ones unchosen, and the brief names what is already proposed", async () => {
  const f = await newFoyer()
  await call("PUT", "/moi/preferences", { exclus: ["coriandre"], a_eviter: [], aime: [], notes: "" }, f.jeton)
  await call("PUT", `/membres/${f.membre.id}`, { profil: { sans_porc: true, repas: repas(2) } }, f.jeton)
  const client = await connecter(f.jeton)
  const avant = await brief(client, { semaine: "2026-W42", nombre: 2 })
  assert.match(avant, /Propose 2 recettes pour 2 repas \(2 portions au total\)/)
  assert.doesNotMatch(avant, /prioritaire/)
  const piquante = recette("Piquant MCP", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }] })
  await ajouter(client, "2026-W42", [recette("Dinde MCP", "turque"), piquante])
  assert.deepEqual(portions(await semaineDuFoyer("2026-W42", f.jeton)), { "Dinde MCP": 2 })
  const apres = await brief(client, { semaine: "2026-W42", nombre: 1, consigne: "un bœuf bourguignon" })
  assert.match(apres, /Déjà proposées cette semaine : \["Dinde MCP"\]/)
  assert.match(apres, /prioritaire sur le reste : un bœuf bourguignon/)
  await ajouter(client, "2026-W42", [recette("Autre MCP", "grecque")])
  assert.deepEqual(portions(await semaineDuFoyer("2026-W42", f.jeton)), { "Dinde MCP": 2, "Autre MCP": 0 })
  await client.close()
})

test("the brief spells out constraints and meals; a recipe one person cannot eat is kept, one with an allergen or that nobody can eat is flagged and never stored", async () => {
  const lignes = (dernier: object) => [{ nom: "filet de dinde", qte: 520, unite: "g" }, { nom: "pâtes", qte: 320, unite: "g" }, { nom: "tomate", qte: 800, unite: "g" }, dernier]
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(6) }, preferences: { exclus: ["riz basmati", "alcool"] } }, f.jeton)
  const emporte = ["emporter", "maison", "emporter", "maison", null, null, null, null, null, null, null, null, null, null]
  await call("POST", "/membres", { nom: "Lina", profil: { allergenes: ["lait"], sans_porc: true, part: 0.5, repas: emporte, micro_ondes: false }, preferences: { exclus: ["pâtes"] } }, f.jeton)
  const client = await connecter(f.jeton)
  const b = await brief(client, { semaine: "2026-W52", nombre: 4 })
  assert.match(b, /Allergies, aucune trace, pour toute la session : lait \(Lina\)/)
  assert.match(b, /Alex : ne mange pas riz basmati \(riz basmati\) ; ne mange pas alcool \(aucun article du catalogue/)
  assert.match(b, /Lina : sans porc/)
  assert.match(b, /Repas à couvrir : 6, dont 2 à emporter, dont 2 sans micro-ondes \(Lina\) : il faut des plats qui se mangent froids/)
  assert.match(b, /- Alex : midi et soir lundi, mardi, mercredi\n- Lina \(demi-portion\) : midi et soir lundi, mardi \(2 à emporter sans micro-ondes\)/)
  const ajout = texte(
    await ajouter(client, "2026-W52", [
      recette("Exclue MCP", "turque"),
      recette("Beurrée MCP", "grecque", { ingredients: lignes({ nom: "beurre doux", qte: 30, unite: "g" }) }),
      recette("Saine MCP", "levantine", { ingredients: lignes({ nom: "huile d'olive", qte: 2, unite: "cs" }) }),
      recette("Personne MCP", "marocaine", { ingredients: lignes({ nom: "riz basmati", qte: 100, unite: "g" }) }),
    ]),
  )
  assert.match(ajout, /\[exclu\] Personne MCP : personne ne peut la manger — Lina ne mange pas pâtes, Alex ne mange pas riz basmati/)
  assert.match(ajout, /\[allergene\] lait : beurre doux \(Beurrée MCP\) — Lina/)
  assert.deepEqual(Object.keys(portions(await semaineDuFoyer("2026-W52", f.jeton))).sort(), ["Exclue MCP", "Saine MCP"])
  await client.close()
})

test("the first batch preselects a liked recipe first and splits the target by person, skipping one someone can no longer eat", async () => {
  const f = await newFoyer()
  const marie = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(3) } }, f.jeton)
  await call("PUT", `/membres/${marie.membre.id}`, { profil: { repas: repas(3) } }, marie.jeton)
  const aimee = (await call("POST", "/recettes", recette("Aimée", "italienne"), f.jeton)).body
  await call("PUT", `/recettes/${aimee.id}/note`, { semaine: "2026-W30", note: "top" }, f.jeton)
  const client = await connecter(f.jeton)
  await ajouter(client, "2026-W44", [recette("Neuve A", "turque"), recette("Neuve B", "grecque")])
  assert.deepEqual(portions(await semaineDuFoyer("2026-W44", f.jeton)), { "Neuve A": 2, "Neuve B": 0, Aimée: 4 })

  const g = await newFoyer("Autre foyer", "Zoé")
  await call("PUT", `/membres/${g.membre.id}`, { profil: { repas: repas(6) } }, g.jeton)
  const beurree = recette("Aimée beurrée", "italienne", { ingredients: [...recette("", "").ingredients, { nom: "beurre doux", qte: 20, unite: "g" }] })
  const b = (await call("POST", "/recettes", beurree, g.jeton)).body
  await call("PUT", `/recettes/${b.id}/note`, { semaine: "2026-W30", note: "top" }, g.jeton)
  await call("POST", "/membres", { nom: "Lina", profil: { allergenes: ["lait"], repas: repas(6) } }, g.jeton)
  const autre = await connecter(g.jeton)
  await ajouter(autre, "2026-W45", [recette("Neuve A", "turque"), recette("Neuve B", "grecque")])
  assert.deepEqual(portions(await semaineDuFoyer("2026-W45", g.jeton)), { "Neuve A": 6, "Neuve B": 6 })
  await client.close()
  await autre.close()
})

test("verifier_recettes sends back the hard problems only: catalogue, microwave cooking, foods to avoid", async () => {
  const f = await newFoyer()
  await call("PUT", `/membres/${f.membre.id}`, { profil: { repas: repas(4) }, preferences: { exclus: [], a_eviter: ["riz basmati"] } }, f.jeton)
  const client = await connecter(f.jeton)
  const verifier = async (recettes: object[]) => texte(await client.callTool({ name: "verifier_recettes", arguments: { semaine: "2026-W46", recettes } }))
  assert.match(await verifier([recette("Piquant MCP", "levantine", { ingredients: [{ nom: "sriracha", qte: 10, unite: "g" }] })]), /« sriracha » absent du catalogue/)
  const micro = recette("Micro MCP", "levantine", { etapes: [{ texte: "Cuire la dinde et le riz basmati au micro-ondes 12 minutes à 800 W.", min: 12 }] })
  assert.match(await verifier([micro]), /Micro MCP : etapes\.0 : cuisson au micro-ondes/)
  assert.match(await verifier([recette("Bonne MCP", "levantine")]), /\[à éviter\] Bonne MCP : riz basmati — Alex préfère éviter riz basmati/)
  // une recette fautive passe quand même le plan à blanc : tout arrive au premier contrôle
  const fautive = recette("Fautive MCP", "levantine", { ingredients: [...recette("x", "x").ingredients, { nom: "sriracha", qte: 10, unite: "g" }] })
  const tout = await verifier([fautive])
  assert.match(tout, /« sriracha » absent du catalogue/)
  assert.match(tout, /\[à éviter\] Fautive MCP : riz basmati/)
  const citron = recette("Citron MCP", "levantine", {
    ingredients: [...recette("x", "x").ingredients, { nom: "citron", qte: 1, unite: "cs" }, { nom: "sriracha", qte: 10, unite: "g" }],
    etapes: [...(recette("x", "x").etapes as object[]), { texte: "Saisir 900 g de filet de dinde, presser le citron dessus.", min: 10 }],
  })
  const une = await verifier([citron])
  assert.match(une, /« cs » impossible pour citron/)
  assert.doesNotMatch(une, /mentionne citron/)
  assert.match(une, /« sriracha » absent du catalogue.*filet de dinde/)
  // la ligne écartée ne couvre que sa recette, et ne masque pas la dose d'un article voisin
  const voisine = recette("Voisine MCP", "levantine", { etapes: [{ texte: "Cuire la dinde, le riz basmati et les tomates ; ajouter le citron", min: 30 }] })
  const jus = { ...citron, ingredients: [...(citron.ingredients as object[]), { nom: "jus de citron", qte: 20, unite: "ml" }], etapes: [...(citron.etapes as object[]), { texte: "Verser 200 ml de jus de citron.", min: 1 }] }
  const deux = await verifier([jus, voisine])
  assert.match(deux, /200 ml de jus de citron/)
  assert.match(deux, /\(Voisine MCP\) mentionne citron/)
  assert.doesNotMatch(deux, /\(Citron MCP\) mentionne citron/)
  await client.close()
})

test("an idea set aside leaves the week but not the library, and its reason reaches the next brief with the date, the season and last week's leftovers", async () => {
  const f = await newFoyer()
  const client = await connecter(f.jeton)
  // la semaine d'avant, validée, laisse des restes
  const r0 = (await call("POST", "/recettes", recette("Avant", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/2026-W40/recettes/${r0.id}`, { portions: 2 }, f.jeton)
  const restes = (await call("POST", "/semaines/2026-W40/plan", {}, f.jeton)).body.rapport.warnings.filter((w: Probleme) => w.code === "reste").map((w: Probleme) => w.texte)
  assert.ok(restes.length > 0)
  // seul ce qui a été coché comme acheté reste au frigo
  assert.doesNotMatch(await brief(client, { semaine: "2026-W41" }), /Restes de la semaine/)
  await call("PUT", `/semaines/2026-W40/courses/${encodeURIComponent(restes[0].split(" : ")[0])}`, { coche: true }, f.jeton)

  await ajouter(client, "2026-W41", [recette("Idée 1", "turque")])
  assert.doesNotMatch(await brief(client, { semaine: "2026-W41" }), /écartées/)
  const id = (await semaineDuFoyer("2026-W41", f.jeton)).propositions[0].recette.id
  const d = await call("DELETE", `/semaines/2026-W41/recettes/${id}`, { raison: "Trop épicé" }, f.jeton)
  assert.deepEqual([d.status, d.body.propositions, d.body.ecartees], [200, [], [{ nom: "Idée 1", raison: "Trop épicé" }]])
  assert.ok((await call("GET", "/recettes", undefined, f.jeton)).body.some((r: any) => r.id === id))
  assert.equal((await call("DELETE", `/semaines/2026-W41/recettes/${id}`, undefined, f.jeton)).status, 404)

  const b = await brief(client, { semaine: "2026-W41", nombre: 1, consigne: "à la place de Idée 1 : Trop épicé" })
  assert.match(b, /Semaine du lundi 5 octobre 2026 ; de saison en octobre : .*potimarron/)
  assert.match(b, /Idées écartées par le foyer cette semaine, à ne pas reproposer :\n- Idée 1 : Trop épicé/)
  assert.ok(b.includes(`Restes de la semaine précédente, à utiliser si ça s'y prête :\n- ${restes[0]}`))
  await client.close()
})

test("the brief lists the household's equipment by name, follows where it shops and steers the season by country", async () => {
  const f = await newFoyer()
  const client = await connecter(f.jeton)
  const reglages = async (r: object) => assert.equal((await call("PUT", "/foyer/reglages", r, f.jeton)).status, 200)
  assert.match(await brief(client, { semaine: "2026-W42" }), /plaques de cuisson et four seulement/)
  await reglages({ equipement: ["four", "robot_cuiseur"], lieu_courses: "marche" })
  const b = await brief(client, { semaine: "2026-W42" })
  assert.match(b, /Équipement du foyer : plaques de cuisson, four, robot cuiseur \(Thermomix, Monsieur Cuisine…\)\. N'utilise aucun autre appareil\./)
  assert.match(b, /Courses au marché : privilégie les produits de saison achetés en vrac/)
  assert.doesNotMatch(b.split("\n").find((l) => l.startsWith("Réglages du foyer"))!, /equipement|lieu_courses|jours_off/)
  // l'équipement possédé n'est pas une liste à employer ; le micro-ondes, coché, ne cuit pas
  assert.match(b, /pas une liste à employer/)
  assert.doesNotMatch(b, /Le micro-ondes ne cuit rien/)
  await reglages({ equipement: ["four", "micro_ondes"] })
  assert.match(await brief(client, { semaine: "2026-W42" }), /Le micro-ondes ne cuit rien pendant la session/)

  await reglages({ pays: "FR" })
  const france = await brief(client, { semaine: "2026-W45" })
  assert.match(france, /de saison en novembre en France : .*potimarron/)
  assert.doesNotMatch(france.split("\n").find((l) => l.startsWith("Réglages du foyer"))!, /pays/)
  await reglages({ pays: "AU" })
  const australie = await brief(client, { semaine: "2026-W46" })
  assert.match(australie, /le foyer vit en Australie : privilégie les produits de saison là-bas en novembre/)
  assert.doesNotMatch(australie.split("\n").find((l) => l.startsWith("Semaine du"))!, /potimarron/)
  assert.equal((await call("PUT", "/foyer/reglages", { pays: "XX" }, f.jeton)).status, 400)
  await client.close()
})

test("without a week the assistant skips the weeks whose menu is already validated", async () => {
  const f = await newFoyer()
  const client = await connecter(f.jeton)
  const validee = semaineCible(AVANT(), 1)
  const r = (await call("POST", "/recettes", recette("Validée", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/${validee}/recettes/${r.id}`, { portions: 2 }, f.jeton)
  assert.equal((await call("POST", `/semaines/${validee}/plan`, {}, f.jeton)).status, 200)
  const suivante = decalerSemaine(validee, 1)
  assert.match(await brief(client, {}), new RegExp(`Semaine ${suivante} :`))
  await ajouter(client, undefined, [recette("Pour la suivante", "turque")])
  assert.deepEqual(Object.keys(portions(await semaineDuFoyer(suivante, f.jeton))), ["Pour la suivante"])
  await client.close()
})

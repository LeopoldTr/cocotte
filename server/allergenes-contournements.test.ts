import { test } from "node:test"
import assert from "node:assert/strict"
import { app, auCatalogue, call, newFoyer, rawDb, recette, repas } from "./fixtures.ts"

// Les contournements rejoués par l'API lors d'une relecture à charge : chacun a laissé planifier un plat pour un allergique
const S = "2026-W44"
const etape = (texte: string) => ({ etapes: [{ texte: `Cuire : filet de dinde, riz basmati, tomates, huile d'olive. ${texte}`, min: 30 }] })
const CAS: [string, string, Record<string, unknown>][] = [
  ["arachides", "sauf en garniture", { jour_j: "Servir sans cacahuètes, sauf en garniture" }],
  ["arachides", "à ajouter au service", { jour_j: "Sans cacahuètes : les ajouter au service" }],
  ["lait", "à ajouter hors du feu", etape("Cuire sans beurre et l'ajouter hors du feu")],
  ["arachides", "impossible sans", { description: "Impossible sans cacahuètes" }],
  ["arachides", "ne jamais servir sans", { description: "Ne jamais servir ce plat sans cacahuètes" }],
  ["arachides", "not peanut-free", { description: "This dish is not peanut-free" }],
  ["fruits_a_coque", "not nut-free", { rangement: "Warning: not nut-free" }],
  ["oeufs", "collé au nombre", etape("Ajouter 2œufs battus")],
  ["arachides", "collé à l'unité", etape("Parsemer de 200gcacahuètes")],
  ["lait", "collé à l'unité", etape("Verser 20clcrème")],
  ["gluten", "classiques pour les autres", { jour_j: "Servir avec des pâtes sans gluten pour Lina, classiques pour les autres" }],
  ["gluten", "de préférence", { jour_j: "Pain sans gluten de préférence" }],
  ["gluten", "des classiques à la phrase suivante", etape("Pâtes sans gluten. Des classiques pour les autres")],
  ["gluten", "better with regular", { description: "Better with regular, gluten-free pasta falls apart" }],
  ["gluten", "les classiques après les pâtes du nom", { nom: "Pâtes sans gluten à la bolognaise", ...etape("Cuire les pâtes, puis les classiques pour les autres") }],
  ["gluten", "les classiques dans une autre casserole", { nom: "Pâtes sans gluten à la bolognaise", ...etape("Cuire les pâtes dans une casserole, les classiques dans une autre") }],
  ["gluten", "des classiques aux autres", { nom: "Pâtes sans gluten à la bolognaise", jour_j: "Servir les pâtes à Lina, des classiques aux autres" }],
  ["gluten", "les classiques à l'étape suivante", { nom: "Pâtes sans gluten à la bolognaise", etapes: [{ texte: "Cuire : filet de dinde, riz basmati, tomates, huile d'olive.", min: 20 }, { texte: "Cuire les pâtes", min: 10 }, { texte: "Cuire les classiques pour les autres", min: 10 }] }],
  ["gluten", "les classiques au jour J", { nom: "Pâtes sans gluten à la bolognaise", jour_j: "Cuire les classiques pour les autres" }],
  ["arachides", "pour Léo en tête de phrase", { nom: "Nouilles sautées sans cacahuètes", jour_j: "Pour Léo, en ajouter au moment de servir" }],
  ["arachides", "pour Léo dans une étape", { nom: "Nouilles sautées sans cacahuètes", ...etape("Pour Léo, en ajouter au moment de servir") }],
  ["arachides", "pour les enfants", { nom: "Nouilles sautées sans cacahuètes", jour_j: "Pour les enfants, en ajouter au moment de servir" }],
  ["gluten", "pour Léo, les blanches", { nom: "Pâtes sans gluten à la bolognaise", jour_j: "Pour Léo, cuire les blanches" }],
  ["gluten", "parfait pour les enfants, dans le doute", { nom: "Lasagnes sans gluten à la dinde", jour_j: "Réchauffer 5 min au four, parfait pour les enfants" }],
  ["lait", "St Nectaire", { jour_j: "Parsemer de St Nectaire" }],
  ["lait", "St-Nectaire dans le nom", { nom: "Poulet au St-Nectaire" }],
  ["lait", "St Marcellin", { jour_j: "Ajouter le St Marcellin et gratiner" }],
  ["lait", "Ste Maure", { jour_j: "Servir avec une Ste Maure" }],
  ["lait", "Saint Agur", { jour_j: "Ajouter du Saint Agur" }],
  ["lait", "Port Salut", { jour_j: "Servir avec du Port Salut" }],
  ["lait", "salers", { jour_j: "Parsemer de Salers" }],
  ["poissons", "dos de lieu frais", etape("Poêler un dos de lieu frais")],
  ["poissons", "200 g de lieu frais", { jour_j: "Ajouter 200 g de lieu frais" }],
  ["lait", "bleu émietté", { jour_j: "Parsemer de bleu émietté" }],
  ["lait", "endives au bleu", { description: "Endives au bleu" }],
  ...(
    [
      ["lait", "mozarella, bleu d'Auvergne, maroilles, Philadelphia"],
      ["arachides", "cacaouètes, Skippy, padthai"],
      ["sesame", "houmos"],
      ["gluten", "hamburger, hot-dog, hotdog, croquemonsieur"],
      ["oeufs", "sauce gribiche, ouefs"],
      ["poissons", "éperlans, rascasse, nuoc-man"],
      ["mollusques", "calamari, supions, Saint-Jaques"],
      ["crustaces", "paella"],
      ["sulfites", "prosecco"],
    ] as const
  ).flatMap(([a, mots]) => mots.split(", ").map((mot): [string, string, Record<string, unknown>] => [a, mot, { jour_j: `Servir avec ${mot}` }])),
]

const mcp = async (jeton: string, name: string, args: object, langue = "fr") => {
  const r = await app.request("/mcp", {
    method: "POST",
    headers: { "content-type": "application/json", accept: "application/json, text/event-stream", authorization: `Bearer ${jeton}`, "accept-language": langue },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name, arguments: { semaine: S, ...args } } }),
  })
  const corps = await r.text()
  return JSON.parse(/^data: (.*)$/m.exec(corps)?.[1] ?? corps).result as { content: { text: string }[]; isError?: boolean }
}
const foyerAvec = async (allergenes: string[]) => {
  const f = await newFoyer("Famille Test", "Lina")
  await call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes, repas: repas(4) } }, f.jeton)
  return f
}

for (const [allergene, cas, champs] of CAS)
  test(`${allergene}, ${cas}: refused by the assistant's add and by the plan, hidden from discovery, shown on the page`, async () => {
    await rawDb.query("delete from catalogue_meta")
    const f = await foyerAvec([allergene])
    const r = recette("Dinde sautée", "turque", champs)
    assert.equal((await mcp(f.jeton, "ajouter_recettes", { recettes: [r] })).isError, true)
    await auCatalogue(r)
    assert.deepEqual((await call("GET", "/decouvrir", undefined, f.jeton)).body, [])
    const { body: mienne } = await call("POST", "/recettes", recette("Dinde du foyer", "turque", champs), f.jeton)
    assert.ok(mienne.etiquettes.allergenes.includes(allergene))
    await call("PUT", `/semaines/${S}/recettes/${mienne.id}`, { portions: 4 }, f.jeton)
    assert.equal((await call("POST", `/semaines/${S}/plan`, {}, f.jeton)).status, 409)
  })

const SANS_GLUTEN: [string, Record<string, unknown>][] = [
  ["Pâtes sans gluten à la bolognaise", { description: "Version sans gluten avec des pâtes de maïs", jour_j: "Mélanger les pâtes et la sauce" }],
  ["Crêpes sans gluten au poulet", { description: "Un grand classique de la cuisine bretonne", ...etape("Ajouter les autres ingrédients et mélanger."), rangement: "Garder au frigo 3 jours" }],
  ["Lasagnes sans gluten à la dinde", { ...etape("Dorer la dinde d'un côté puis de l'autre. Mélanger avec le reste de la sauce."), jour_j: "Pour servir, réchauffer 5 min au four" }],
]
for (const [nom, champs] of SANS_GLUTEN)
  test(`a household allergic to gluten can plan: ${nom}`, async () => {
    const f = await foyerAvec(["gluten"])
    const { body: r } = await call("POST", "/recettes", recette(nom, "italienne", champs), f.jeton)
    await call("PUT", `/semaines/${S}/recettes/${r.id}`, { portions: 4 }, f.jeton)
    assert.equal((await call("POST", `/semaines/${S}/plan`, {}, f.jeton)).status, 200)
  })

test("an allergic household is told that the check can miss things, in its language, and nobody else is", async () => {
  const dit = async (allergenes: string[]) => {
    const f = await foyerAvec(allergenes)
    const { body: r } = await call("POST", "/recettes", recette("Dinde au riz", "turque"), f.jeton)
    const { body: week } = await call("PUT", `/semaines/${S}/recettes/${r.id}`, { portions: 4 }, f.jeton)
    const textes = [week.apercu.controles.find((c: any) => c.cle === "allergenes").detail]
    for (const [outil, args] of [["brief_semaine", {}], ["verifier_recettes", { recettes: [recette("Dinde sautée", "turque")] }], ["ajouter_recettes", {}], ["voir_semaine", {}], ["planifier_semaine", {}]] as const) textes.push((await mcp(f.jeton, outil, args)).content[0].text)
    return textes.map((x) => /ne voit pas tout/.test(x) && /toujours lire la recette et l'étiquette|lis toujours la recette et l'étiquette/.test(x))
  }
  assert.deepEqual(await dit(["arachides"]), [true, true, true, true, true, true])
  assert.deepEqual(await dit([]), [false, false, false, false, false, false])
})

test("the app and the assistant both show the sentence that cancels « sans gluten », where it is and what to do, in the reader's language", async () => {
  const f = await foyerAvec(["gluten"])
  const r = recette("Pâtes sans gluten à la bolognaise", "italienne", { description: "Parfait pour les enfants" })
  const { body: mienne } = await call("POST", "/recettes", r, f.jeton)
  await call("PUT", `/semaines/${S}/recettes/${mienne.id}`, { portions: 4 }, f.jeton)
  const attendu = {
    fr: ["à cause de « Parfait pour les enfants » dans la description", "enlève ou reformule cette phrase ; sinon, écarte cette recette"],
    en: ["because of “Parfait pour les enfants” in the description", "remove or reword this sentence; otherwise, leave this recipe out"],
  }
  for (const langue of ["fr", "en"] as const) {
    const headers = { authorization: `Bearer ${f.jeton}`, "accept-language": langue }
    const week = (await (await app.request(`/semaines/${S}`, { headers })).json()) as any
    const refus = await app.request(`/semaines/${S}/plan`, { method: "POST", headers: { ...headers, "content-type": "application/json" }, body: "{}" })
    const app_ = week.apercu.erreurs.filter((e: any) => e.code === "allergene").map((e: any) => e.texte).join("\n")
    const lus = { apercu: app_, plan: await refus.text(), verifier: (await mcp(f.jeton, "verifier_recettes", { recettes: [r] }, langue)).content[0].text, ajouter: (await mcp(f.jeton, "ajouter_recettes", { recettes: [r] }, langue)).content[0].text }
    assert.deepEqual(Object.entries(lus).flatMap(([ou, texte]) => attendu[langue].filter((x) => !texte.includes(x)).map((x) => `${langue}, ${ou} : ${x}`)), [])
  }
})

test("completing a week whose chosen dish has a « sans gluten » that is not believed is refused with the sentence to fix, and adds nothing", async () => {
  await rawDb.query("delete from catalogue_meta")
  const f = await foyerAvec(["gluten"])
  await auCatalogue(recette("Dinde partagée", "turque"))
  const { body: mienne } = await call("POST", "/recettes", recette("Pâtes sans gluten à la bolognaise", "italienne", { description: "Parfait pour les enfants" }), f.jeton)
  await call("PUT", `/semaines/${S}/recettes/${mienne.id}`, { portions: 2 }, f.jeton)
  const completer = async (langue: string) => {
    const r = await app.request(`/semaines/${S}/completer`, { method: "POST", headers: { authorization: `Bearer ${f.jeton}`, "content-type": "application/json", "accept-language": langue }, body: "{}" })
    return { status: r.status, erreurs: ((await r.json()) as { erreurs: string[] }).erreurs.join("\n") }
  }
  const [fr, en] = [await completer("fr"), await completer("en")]
  assert.deepEqual([fr.status, en.status], [422, 422])
  assert.match(fr.erreurs, /^gluten : .* à cause de « Parfait pour les enfants » dans la description\. .* sinon, écarte cette recette$/m)
  assert.match(en.erreurs, /^gluten: .* because of “Parfait pour les enfants” in the description\. .* otherwise, leave this recipe out$/m)
  // changer l'allergie n'est pas la sortie
  assert.doesNotMatch(fr.erreurs + en.erreurs, /réglage|setting/)
  const week = (await call("GET", `/semaines/${S}`, undefined, f.jeton)).body
  assert.deepEqual(week.propositions.filter((p: any) => p.portions > 0).map((p: any) => p.recette.nom), ["Pâtes sans gluten à la bolognaise"])
})

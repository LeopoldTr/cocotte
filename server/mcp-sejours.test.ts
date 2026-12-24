import { test } from "node:test"
import assert from "node:assert/strict"
import { Client } from "@modelcontextprotocol/sdk/client/index.js"
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js"
import { app, call, newFoyer, recette } from "./fixtures.ts"

const connecter = async (jeton: string) => {
  const client = new Client({ name: "test", version: "1.0.0" })
  await client.connect(new StreamableHTTPClientTransport(new URL("http://test/mcp"), { requestInit: { headers: { authorization: `Bearer ${jeton}` } }, fetch: async (url, init) => app.request(String(url), init) }))
  const outil = async (name: string, args: object = {}) => {
    const r = await client.callTool({ name, arguments: { ...args } })
    return { texte: (r.content as { text: string }[]).map((c) => c.text).join("\n"), erreur: r.isError === true }
  }
  return { client, outil }
}
const DATES = { debut: { jour: "2026-10-07", moment: "soir" }, fin: { jour: "2026-10-09", moment: "midi" } }

test("the assistant plans a trip, works on its week, changes it and cancels it, with the member's own rights", async () => {
  const f = await newFoyer("Maison", "Alex")
  await call("POST", "/membres", { nom: "Lina", profil: { allergenes: ["arachides"] } }, f.jeton)
  const { client, outil } = await connecter(f.jeton)
  assert.match((await outil("prevoir_sejour", { lieu: "Le chalet", ...DATES, personnes: ["Zoé"] })).texte, /« Zoé » ne désigne pas une seule personne de la maison : Alex, Lina/)
  const cree = await outil("prevoir_sejour", { lieu: "Le chalet", ...DATES, invites: [{ nom: "Noé", profil: { allergenes: ["lait"] } }] })
  assert.match(cree.texte, /Le chalet \[[0-9a-f]{8}\] : séjour du 2026-10-07 soir au 2026-10-09 midi, à venir ; Alex, Lina, Noé/)
  assert.match((await outil("voir_sejours")).texte, /Maison \[[0-9a-f]{8}\] : maison ; Alex, Lina \(son prochain repas\)/)

  // sans semaine, celle du séjour ; les allergies de la maison comptent
  const vue = await outil("voir_semaine", { foyer: "le chalet" })
  assert.match(vue.texte, /Foyer : Le chalet\.\nSemaine 2026-W41/)
  assert.match((await outil("brief_semaine", { foyer: "Le chalet" })).texte, /arachides \(Lina\)/)
  await outil("ajouter_recettes", { foyer: "Le chalet", semaine: "2026-W41", recettes: [recette("Dinde du chalet", "turque")] })
  assert.match((await outil("planifier_semaine", { foyer: "Le chalet", semaine: "2026-W41" })).texte, /Dinde du chalet/)
  assert.doesNotMatch((await outil("voir_semaine", { semaine: "2026-W41" })).texte, /Dinde du chalet/)
  assert.match((await outil("voir_semaine", { semaine: "2026-W41" })).texte, /Absents une partie de la semaine : Alex, Lina\./)

  const change = await outil("modifier_sejour", { foyer: "Le chalet", fin: { jour: "2026-10-08", moment: "soir" } })
  assert.match(change.texte, /Le chalet, semaine 2026-W41, déjà validée et inchangée :\n- Alex ne sera pas là : 1 repas en trop, vendredi midi/)
  assert.match((await outil("modifier_sejour", { foyer: "Le chalet", annuler: true })).texte, /^Séjour annulé\./)
  assert.equal((await outil("modifier_sejour", { foyer: "Maison", annuler: true })).erreur, true)
  await client.close()
})

test("the assistant of someone who only has the trip's code reaches neither the home nor its people", async () => {
  const f = await newFoyer("Maison", "Alex")
  const t = (await call("POST", "/moi/sejours", { nom: "Le chalet", ...DATES }, f.jeton)).body
  const invite = (await call("POST", "/foyers/rejoindre", { code: t.foyer.code, nom: "Noé" })).body
  const { client, outil } = await connecter(invite.jeton)
  assert.doesNotMatch((await outil("voir_sejours")).texte, /Maison/)
  for (const foyer of ["Maison", f.foyer.id]) {
    const r = await outil("voir_semaine", { foyer })
    assert.deepEqual([r.erreur, /ne désigne pas un seul foyer/.test(r.texte)], [true, true])
  }
  await client.close()
})

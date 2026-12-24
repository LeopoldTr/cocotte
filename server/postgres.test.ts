import { test } from "node:test"
import assert from "node:assert/strict"
import { createApp, loadData } from "./app.ts"
import { migrate, postgresDb } from "./db.ts"

const url = process.env.TEST_DATABASE_URL

// Les tests d'API tournent sur PGlite ; celui-ci vérifie le vrai pilote postgres.js quand une base de test est fournie.
test("the postgres driver round-trips json columns", { skip: !url }, async () => {
  const db = postgresDb(url!)
  try {
    await migrate(db)
    // avant la semaine testée : elle se sert en entier quel que soit le jour du test
    const app = createApp({ now: () => new Date("2026-09-01T08:00:00Z"), db, data: loadData(new URL("..", import.meta.url)) })
    const call = async (method: string, path: string, body?: unknown, jeton?: string) => {
      const headers: Record<string, string> = { "content-type": "application/json", ...(jeton ? { authorization: `Bearer ${jeton}` } : {}) }
      const res = await app.request(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) })
      return { status: res.status, body: await res.json() }
    }
    const f = (await call("POST", "/foyers", { nom: "Intégration", membre: "Alex" })).body
    assert.equal((await call("GET", "/moi", undefined, f.jeton)).body.foyer.reglages.budget_max, 100)
    assert.equal((await call("GET", "/semaines/2026-W41", undefined, f.jeton)).body.objectif, 10)
    // postgres.js rend les bigint en texte : l'identifiant d'un événement reste un nombre
    const { code } = (await call("POST", "/foyer/code", {}, f.jeton)).body
    assert.equal(typeof (await call("GET", "/moi", undefined, f.jeton)).body.evenements[0].id, "number")
    const ingredients = [{ nom: "filet de dinde", qte: 520, unite: "g" }, { nom: "riz basmati", qte: 320, unite: "g" }]
    const r = (await call("POST", "/recettes", { nom: "Dinde", cuisine: "levantine", portions: 4, ingredients, etapes: [{ texte: "Cuire la dinde et le riz basmati", min: 30 }, { texte: "Laisser refroidir", min: 10 }], frigo_jours: 3, congelable: true }, f.jeton)).body
    const week = await call("PUT", `/semaines/2026-W41/recettes/${r.id}`, { portions: 2 }, f.jeton)
    assert.equal(week.status, 200)
    assert.equal(week.body.portions, 2)
    const plan = await call("POST", "/semaines/2026-W41/plan", {}, f.jeton)
    assert.deepEqual([plan.status, plan.body.session_statut, plan.body.session_erreurs, plan.body.menu.plats[0].portions], [200, "prete", [], 2])
    // deux téléphones cochent deux étapes au même instant : aucune coche ne s'écrase
    const j = (await call("POST", "/foyers/rejoindre", { code, nom: "Sam" })).body
    for (let tour = 0; tour < 5; tour++) {
      const fait = tour % 2 === 0
      await Promise.all([call("PATCH", "/semaines/2026-W41/session/1", { fait }, f.jeton), call("PATCH", "/semaines/2026-W41/session/2", { fait }, j.jeton)])
      const session = (await call("GET", "/semaines/2026-W41", undefined, f.jeton)).body.menu.session
      assert.deepEqual(session.map((st: { fait: boolean }) => st.fait), [fait, fait])
    }
    const ecartee = await call("DELETE", `/semaines/2026-W41/recettes/${r.id}`, { raison: "Pas envie" }, f.jeton)
    assert.deepEqual([ecartee.status, ecartee.body.ecartees, ecartee.body.generation_statut], [200, [{ nom: "Dinde", raison: "Pas envie" }], null])
    // un séjour : dates et listes d'identifiants passent par le vrai pilote, et une allergie de la maison y arrive
    const t = (await call("POST", "/moi/sejours", { nom: "Le chalet", debut: { jour: "2026-10-07", moment: "soir" }, fin: { jour: "2026-10-09", moment: "midi" } }, f.jeton)).body
    assert.deepEqual([t.foyer.sejour.debut, (await call("GET", "/semaines/2026-W41", undefined, f.jeton)).body.objectif], [{ jour: "2026-10-07", moment: "soir" }, 12])
    await call("PUT", `/membres/${f.membre.id}`, { profil: { allergenes: ["lait"] } }, f.jeton)
    const la = (await call("GET", "/moi", undefined, t.jeton)).body
    assert.deepEqual(la.membres.map((m: { nom: string; profil: { allergenes: string[] } }) => [m.nom, m.profil.allergenes]), [["Alex", ["lait"]], ["Sam", []]])
    assert.equal((await call("PUT", `/membres/${t.membre.id}`, { profil: { allergenes: [] } }, t.jeton)).status, 409)
    const annule = await call("POST", "/foyer/sejour/annuler", {}, t.jeton)
    assert.deepEqual([annule.status, annule.body.sejour.annule], [200, true])
  } finally {
    await db.close()
  }
})

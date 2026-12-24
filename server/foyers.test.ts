import { createHash } from "node:crypto"
import { copyFileSync, mkdtempSync, readdirSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { test } from "node:test"
import assert from "node:assert/strict"
import { PGlite } from "@electric-sql/pglite"
import { createApp, loadData } from "./app.ts"
import { migrate, type Db } from "./db.ts"
import { AVANT, call, rawDb, newFoyer, PROFIL, repas, recette } from "./fixtures.ts"

test("creating a household returns an invite code and a device token", async () => {
  const r = await call("POST", "/foyers", { nom: "Famille Test", membre: "Alex" })
  assert.equal(r.status, 201)
  assert.match(r.body.foyer.code, /^[A-Z2-9]{8}$/)
  assert.ok(r.body.jeton.length >= 40)
  const moi = await call("GET", "/moi", undefined, r.body.jeton)
  assert.equal(moi.status, 200)
  assert.equal(moi.body.membre.nom, "Alex")
  assert.equal(moi.body.foyer.reglages.budget_max, 100)
})

test("a household starts from a first name, with the onboarding still to do", async () => {
  const r = await call("POST", "/foyers", { membre: "Alex" })
  assert.equal(r.status, 201)
  assert.equal(r.body.foyer.nom, "Foyer de Alex")
  const moi = (await call("GET", "/moi", undefined, r.body.jeton)).body
  assert.deepEqual(moi.membre, { id: r.body.membre.id, nom: "Alex", preferences: { exclus: [], a_eviter: [], aime: [], notes: "" }, profil: PROFIL, telephone: true })
  const { cuisines, ...reglages } = moi.foyer.reglages
  assert.deepEqual(reglages, { budget_max: 100, session_max_min: 240, anti_repetition_semaines: 4, equipement: [], contenants: "", lieu: "", style: "", cuisiniers: 1, jour_session: 7, jours_off: [], jour_courses: null, lieu_courses: null, pays: null, congelateur: null, pret: false })
  assert.equal(moi.foyer.objectif, 10)
  assert.deepEqual(moi.membres, [{ ...moi.membre, suit: false, modifiable: true, retirable: true }])
  assert.deepEqual(moi.evenements, [])
})

test("joining lists the people of the household and lets a phone take one over", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/membres", { nom: "Sam", profil: { part: 0.5 } }, f.jeton)).body
  // un code dicté : minuscules, espace ou tiret
  const p = await call("POST", "/foyers/personnes", { code: `${f.foyer.code.slice(0, 4).toLowerCase()} ${f.foyer.code.slice(4)}` })
  assert.equal(p.status, 200)
  assert.deepEqual(p.body, {
    foyer: { nom: "Famille Test" },
    membres: [
      { id: f.membre.id, nom: "Alex", telephone: true, part: 1 },
      { id: sam.id, nom: "Sam", telephone: false, part: 0.5 },
    ],
  })
  const inconnu = await call("POST", "/foyers/personnes", { code: "ZZZZ ZZZZ" })
  assert.deepEqual([inconnu.status, inconnu.body.erreurs], [404, ["code d'invitation inconnu"]])

  const s = await call("POST", "/foyers/rejoindre", { code: `${f.foyer.code.slice(0, 4)}-${f.foyer.code.slice(4)}`, membre: sam.id })
  assert.equal(s.status, 201)
  assert.deepEqual([s.body.foyer.id, s.body.membre], [f.foyer.id, { id: sam.id, nom: "Sam" }])
  const moiSam = (await call("GET", "/moi", undefined, s.body.jeton)).body
  assert.deepEqual([moiSam.membre.id, moiSam.membre.telephone], [sam.id, true])

  // réclamer quelqu'un qui a déjà un téléphone déconnecte l'ancien
  const l = await call("POST", "/foyers/rejoindre", { code: f.foyer.code, membre: f.membre.id })
  assert.equal(l.status, 201)
  assert.equal((await call("GET", "/moi", undefined, f.jeton)).status, 401)
  const moi = (await call("GET", "/moi", undefined, l.body.jeton)).body
  assert.equal(moi.membre.id, f.membre.id)
  assert.deepEqual(moi.membres.map((m: any) => m.nom), ["Alex", "Sam"])
  assert.deepEqual(moi.evenements.map((e: any) => [e.membre, e.type, e.details]), [["Alex", "reclame", {}], ["Sam", "reclame", {}], ["Alex", "ajoute", { nom: "Sam" }]])

  const autre = await newFoyer("Autres", "Zoé")
  assert.equal((await call("POST", "/foyers/rejoindre", { code: autre.foyer.code, membre: sam.id })).status, 404)
  assert.equal((await call("POST", "/foyers/rejoindre", { code: f.foyer.code })).status, 400)
})

test("deleting the household erases its members and recipes, and only that household", async () => {
  const f = await newFoyer()
  const a = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  assert.equal((await call("POST", "/recettes", recette("Dinde tomate", "levantine"), f.jeton)).status, 201)
  const autre = await newFoyer("Autres", "Zoé")
  assert.equal((await call("DELETE", "/foyer", undefined, a.jeton)).status, 204)
  assert.equal((await call("GET", "/moi", undefined, f.jeton)).status, 401)
  assert.deepEqual(await rawDb.query("select 1 from recettes where foyer_id = $1", [f.foyer.id]), [])
  assert.deepEqual(await rawDb.query("select 1 from membres where foyer_id = $1", [f.foyer.id]), [])
  assert.equal((await call("GET", "/moi", undefined, autre.jeton)).status, 200)
  assert.equal((await call("DELETE", "/foyer")).status, 401)
})

test("signing out of a phone keeps the person, who comes back without a duplicate", async () => {
  const f = await newFoyer()
  const a = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  assert.equal((await call("POST", "/moi/deconnexion", undefined, a.jeton)).status, 204)
  assert.equal((await call("GET", "/moi", undefined, a.jeton)).status, 401)
  const membres = (await call("GET", "/moi", undefined, f.jeton)).body.membres
  assert.deepEqual(membres.map((m: any) => [m.nom, m.telephone]), [["Alex", true], ["Marie", false]])
  const retour = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, membre: a.membre.id })).body
  const moi = (await call("GET", "/moi", undefined, retour.jeton)).body
  assert.equal(moi.membre.id, a.membre.id)
  assert.equal(moi.membres.length, 2)
  assert.deepEqual(moi.evenements.map((e: any) => [e.membre, e.type]), [["Marie", "reclame"], ["Marie", "deconnecte"], ["Marie", "rejoint"]])
})

test("anyone can declare and edit people without a phone, but only their own profile among the others", async () => {
  const f = await newFoyer()
  const a = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  const ajout = await call("POST", "/membres", { nom: "Sam", profil: { part: 0.5, allergenes: ["arachides"] }, preferences: { exclus: ["poivron"] } }, f.jeton)
  assert.equal(ajout.status, 201)
  const sam = ajout.body
  assert.deepEqual(sam, {
    id: sam.id,
    nom: "Sam",
    preferences: { exclus: ["poivron"], a_eviter: [], aime: [], notes: "" },
    profil: { ...PROFIL, part: 0.5, allergenes: ["arachides"] },
    telephone: false,
    suit: false,
    modifiable: true,
    retirable: true,
  })
  const modif = await call("PUT", `/membres/${sam.id}`, { nom: "Samuel", profil: { regime: "vegetarien" }, preferences: { aime: ["pâtes"] } }, a.jeton)
  assert.equal(modif.status, 200)
  assert.deepEqual(
    [modif.body.nom, modif.body.profil, modif.body.preferences],
    ["Samuel", { ...PROFIL, part: 0.5, allergenes: ["arachides"], regime: "vegetarien" }, { exclus: ["poivron"], a_eviter: [], aime: ["pâtes"], notes: "" }],
  )
  const refus = await call("PUT", `/membres/${f.membre.id}`, { profil: { part: 0.5 } }, a.jeton)
  assert.deepEqual([refus.status, refus.body.erreurs], [403, ["tu ne peux modifier que ton profil et ceux des personnes sans téléphone"]])
  assert.equal((await call("PUT", `/membres/${a.membre.id}`, { profil: { sans_porc: true } }, a.jeton)).body.profil.sans_porc, true)
  const autre = await newFoyer("Autres", "Zoé")
  assert.equal((await call("PUT", `/membres/${sam.id}`, { nom: "Volé" }, autre.jeton)).status, 404)
  const invalide = await call("PUT", `/membres/${sam.id}`, { profil: { allergenes: ["noix"], repas: ["maison"] } }, f.jeton)
  assert.equal(invalide.status, 400)
  assert.deepEqual(invalide.body.erreurs.map((e: string) => e.split(" : ")[0]), ["profil.allergenes.0", "profil.repas"])
})

test("the weekly target follows who eats which meal, a child counting for half", async () => {
  const f = await newFoyer()
  await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })
  const objectif = async (jeton = f.jeton) => (await call("GET", "/semaines/2026-W41", undefined, jeton)).body.objectif
  assert.equal(await objectif(), 20)
  // à la cantine le midi sauf le mercredi, pas de week-end préparé à l'avance
  const cantine = [null, "maison", null, "maison", "maison", "maison", null, "maison", null, "maison", null, null, null, null]
  await call("POST", "/membres", { nom: "Sam", profil: { part: 0.5, repas: cantine } }, f.jeton)
  await call("POST", "/membres", { nom: "Lou", profil: { part: 0.5, repas: cantine } }, f.jeton)
  // mange toujours ailleurs : ni portions ni place à table
  await call("POST", "/membres", { nom: "Mamie", profil: { repas: repas(0) } }, f.jeton)
  assert.equal(await objectif(), 26)
  assert.equal((await call("GET", "/moi", undefined, f.jeton)).body.foyer.objectif, 26)
  // trois personnes à table : 7 portions servent lundi midi, lundi soir et mardi midi
  const r = (await call("POST", "/recettes", recette("Pour trois", "levantine"), f.jeton)).body
  await call("PUT", `/semaines/2026-W41/recettes/${r.id}`, { portions: 7 }, f.jeton)
  const plat = (await call("POST", "/semaines/2026-W41/plan", {}, f.jeton)).body.menu.plats[0]
  assert.deepEqual([plat.jours, plat.repas], [[1, 1, 2], ["midi", "soir", "midi"]])

  const absent = await newFoyer("Jamais là", "Zoé")
  await call("PUT", `/membres/${absent.membre.id}`, { profil: { repas: repas(0) } }, absent.jeton)
  assert.equal(await objectif(absent.jeton), 1)
})

test("joining with the invite code adds a member to the same household", async () => {
  const f = await newFoyer()
  const j = await call("POST", "/foyers/rejoindre", { code: f.foyer.code.toLowerCase(), nom: "Marie" })
  assert.equal(j.status, 201)
  assert.equal(j.body.foyer.id, f.foyer.id)
  const moi = await call("GET", "/moi", undefined, f.jeton)
  assert.deepEqual(moi.body.membres.map((m: any) => m.nom).sort(), ["Alex", "Marie"])
  assert.equal((await call("POST", "/foyers/rejoindre", { code: "ZZZZZZZZ", nom: "X" })).status, 404)
})

test("each member keeps their own preferences", async () => {
  const f = await newFoyer()
  const j = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  const put = await call("PUT", "/moi/preferences", { exclus: ["coriandre fraîche"], a_eviter: ["poisson"], aime: ["levantine"], notes: "" }, j.jeton)
  assert.equal(put.status, 200)
  const moi = (await call("GET", "/moi", undefined, f.jeton)).body
  assert.deepEqual(moi.membre.preferences.exclus, [])
  assert.deepEqual(moi.membres.find((m: any) => m.nom === "Marie").preferences.exclus, ["coriandre fraîche"])
})

test("household settings merge partial updates and explain invalid values in French", async () => {
  const f = await newFoyer()
  const r = await call("PUT", "/foyer/reglages", { budget_max: 80, cuisiniers: 2, jour_session: 6, congelateur: 12, pret: true }, f.jeton)
  assert.equal(r.status, 200)
  const { budget_max, session_max_min, cuisiniers, jour_session, congelateur, pret } = r.body.reglages
  assert.deepEqual([budget_max, session_max_min, cuisiniers, jour_session, congelateur, pret], [80, 240, 2, 6, 12, true])
  assert.equal((await call("PUT", "/foyer/reglages", { congelateur: null }, f.jeton)).body.reglages.congelateur, null)
  const hors = await call("PUT", "/foyer/reglages", { budget_max: -1, cuisiniers: 3, jour_session: 0, congelateur: 2.5 }, f.jeton)
  assert.equal(hors.status, 400)
  assert.deepEqual(hors.body.erreurs, [
    "budget_max : Trop petit : nombre doit être >0",
    "cuisiniers : Option invalide : une valeur parmi 1|2 attendue",
    "jour_session : Option invalide : une valeur parmi 1|2|3|4|5|6|7 attendue",
    "congelateur : Entrée invalide : entier attendu, nombre reçu",
  ])
  // l'APK déjà installé envoie encore les réglages retirés : ils sont ignorés
  const ancien = await call("PUT", "/foyer/reglages", { portions_semaine: 12, exclus: ["porc"], budget_max: 90 }, f.jeton)
  assert.deepEqual([ancien.status, ancien.body.reglages.budget_max, "portions_semaine" in ancien.body.reglages, "exclus" in ancien.body.reglages], [200, 90, false, false])
  assert.deepEqual((await call("POST", "/foyers", {})).body.erreurs, ["membre : Entrée invalide : chaîne de caractères attendu, indéfini reçu"])
})

test("the household's recent activity is told in events, a burst of settings changes in one", async () => {
  const f = await newFoyer()
  const a = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "Marie" })).body
  const reglages = (body: object, jeton = f.jeton) => call("PUT", "/foyer/reglages", body, jeton)
  const evenements = async () => (await call("GET", "/moi", undefined, f.jeton)).body.evenements
  await reglages({ budget_max: 80 })
  // une valeur inchangée et la fin de l'accueil ne se racontent pas
  await reglages({ jour_session: 6, budget_max: 80, pret: true })
  await reglages({ pret: true })
  let [dernier] = await evenements()
  assert.deepEqual([typeof dernier.id, dernier.membre, dernier.type, dernier.details], ["number", "Alex", "reglages", { cles: ["budget_max", "jour_session"] }])
  // dans les 10 minutes, l'événement est complété et rajeuni
  await rawDb.query("update evenements set cree_le = now() - interval '9 minutes' where id = $1", [dernier.id])
  await reglages({ session_max_min: 200 })
  ;[dernier] = await evenements()
  assert.deepEqual(dernier.details, { cles: ["budget_max", "jour_session", "session_max_min"] })
  assert.ok(Date.now() - Date.parse(dernier.cree_le) < 60_000)
  await rawDb.query("update evenements set cree_le = now() - interval '11 minutes' where id = $1", [dernier.id])
  await reglages({ session_max_min: 180 })
  await reglages({ congelateur: 12 }, a.jeton)
  await call("POST", "/foyer/code", {}, f.jeton)
  await reglages({ budget_max: 70 })
  assert.deepEqual((await evenements()).map((e: any) => [e.membre, e.type, e.details]), [
    ["Alex", "reglages", { cles: ["budget_max"] }],
    ["Alex", "code", {}],
    ["Marie", "reglages", { cles: ["congelateur"] }],
    ["Alex", "reglages", { cles: ["session_max_min"] }],
    ["Alex", "reglages", { cles: ["budget_max", "jour_session", "session_max_min"] }],
    ["Marie", "rejoint", {}],
  ])
  for (let i = 0; i < 30; i++) await call("POST", "/foyer/code", {}, f.jeton)
  assert.deepEqual(new Set((await evenements()).map((e: any) => e.type)), new Set(["code"]))
  assert.equal((await evenements()).length, 30)
})

test("migrating moves the household's exclusions to every member and fills in the new settings", async () => {
  const dir = mkdtempSync(join(tmpdir(), "mig-"))
  const source = new URL("./migrations/", import.meta.url)
  for (const f of readdirSync(source).filter((f) => f < "008")) copyFileSync(new URL(f, source), join(dir, f))
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db, pathToFileURL(dir + "/"))
  const avant = { budget_max: 80, portions_semaine: 20, session_max_min: 240, anti_repetition_semaines: 4, cuisines: ["turque"], exclus: ["coriandre", "abats"], a_eviter: ["poisson"], materiel: [], contenants: "", lieu: "", style: "" }
  const foyer = async (nom: string, code: string, reglages = avant) =>
    (await db.query("insert into foyers (nom, code, reglages) values ($1, $2, $3::text::jsonb) returning id", [nom, code, JSON.stringify(reglages)]))[0].id
  const famille = await foyer("Famille", "AAAA2222")
  const seul = await foyer("Seul", "BBBB2222", { ...avant, exclus: [], a_eviter: [] })
  await foyer("Vide", "CCCC2222")
  await db.query(
    `insert into membres (foyer_id, nom, jeton_hash, preferences) values
     ($1, 'Alex', $3, '{"exclus": ["coriandre"], "a_eviter": [], "aime": ["levantine"], "notes": "épicé"}'),
     ($1, 'Marie', 'b', default), ($1, 'Zoé', 'c', default), ($2, 'Camille', 'd', default)`,
    [famille, seul, createHash("sha256").update("jeton-l").digest("hex")],
  )
  await migrate(db)
  const membres = Object.fromEntries((await db.query("select nom, preferences, profil from membres")).map((r) => [r.nom, r]))
  const herites = { exclus: ["coriandre", "abats"], a_eviter: ["poisson"], aime: [], notes: "" }
  assert.deepEqual(membres["Alex"].preferences, { exclus: ["coriandre", "abats"], a_eviter: ["poisson"], aime: ["levantine"], notes: "épicé" })
  assert.deepEqual([membres["Marie"].preferences, membres["Zoé"].preferences], [herites, herites])
  assert.deepEqual(membres["Camille"].preferences, { exclus: [], a_eviter: [], aime: [], notes: "" })
  assert.deepEqual(membres["Camille"].profil, PROFIL)
  const reglages = Object.fromEntries((await db.query("select nom, reglages from foyers")).map((r) => [r.nom, r.reglages]))
  assert.deepEqual(reglages["Famille"], {
    budget_max: 80,
    session_max_min: 240,
    anti_repetition_semaines: 4,
    cuisines: ["turque"],
    contenants: "",
    lieu: "",
    style: "",
    cuisiniers: 2,
    jour_session: 7,
    congelateur: null,
    pret: true,
    equipement: [],
    jours_off: [],
    jour_courses: null,
    lieu_courses: null,
    pays: null,
  })
  assert.deepEqual([reglages["Seul"].cuisiniers, reglages["Vide"].cuisiniers], [1, 1])
  // les réglages migrés passent le nouveau schéma
  const app = createApp({ now: AVANT, db, data: loadData(new URL("..", import.meta.url)) })
  const auth = { "content-type": "application/json", authorization: "Bearer jeton-l" }
  assert.equal((await (await app.request("/moi", { headers: auth })).json()).foyer.objectif, 30)
  assert.equal((await app.request("/foyer/reglages", { method: "PUT", headers: auth, body: JSON.stringify({ budget_max: 90 }) })).status, 200)
})

test("rotating the invite code invalidates the old one", async () => {
  const f = await newFoyer()
  const r = await call("POST", "/foyer/code", {}, f.jeton)
  assert.equal(r.status, 200)
  assert.notEqual(r.body.code, f.foyer.code)
  assert.equal((await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "X" })).status, 404)
  assert.equal((await call("POST", "/foyers/rejoindre", { code: r.body.code, nom: "X" })).status, 201)
})

test("a member can leave, remove people without a phone, and remove members who joined after them", async () => {
  const f = await newFoyer()
  const sam = (await call("POST", "/membres", { nom: "Sam" }, f.jeton)).body
  const b = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "B" })).body
  const c = (await call("POST", "/foyers/rejoindre", { code: f.foyer.code, nom: "C" })).body
  const vus = (await call("GET", "/moi", undefined, b.jeton)).body.membres
  assert.deepEqual(vus.map((m: any) => [m.nom, m.modifiable, m.retirable]), [["Alex", false, false], ["Sam", true, true], ["B", true, true], ["C", false, true]])
  assert.equal((await call("DELETE", `/membres/${f.membre.id}`, undefined, b.jeton)).status, 404)
  assert.equal((await call("DELETE", `/membres/${sam.id}`, undefined, b.jeton)).status, 204)
  assert.equal((await call("DELETE", `/membres/${c.membre.id}`, undefined, b.jeton)).status, 204)
  assert.equal((await call("GET", "/moi", undefined, c.jeton)).status, 401)
  assert.equal((await call("DELETE", `/membres/${b.membre.id}`, undefined, b.jeton)).status, 204)
  const moi = (await call("GET", "/moi", undefined, f.jeton)).body
  assert.deepEqual(moi.membres.map((m: any) => m.nom), ["Alex"])
  assert.deepEqual(moi.evenements.slice(0, 3).map((e: any) => [e.membre, e.type, e.details]), [["B", "quitte", {}], ["B", "retire", { nom: "C" }], ["B", "retire", { nom: "Sam" }]])
})

test("renaming the household updates its name for its members only", async () => {
  const f = await newFoyer("Ancien nom")
  const autre = await newFoyer("Autre foyer")
  const r = await call("PUT", "/foyer", { nom: "  Les Martin  " }, f.jeton)
  assert.deepEqual([r.status, r.body], [200, { nom: "Les Martin" }])
  const moi = (await call("GET", "/moi", undefined, f.jeton)).body
  assert.equal(moi.foyer.nom, "Les Martin")
  assert.deepEqual(moi.evenements.map((e: { type: string }) => e.type), ["renomme"])
  assert.equal((await call("GET", "/moi", undefined, autre.jeton)).body.foyer.nom, "Autre foyer")
})

test("renaming the household refuses an empty name", async () => {
  const f = await newFoyer("Ancien nom")
  assert.equal((await call("PUT", "/foyer", { nom: "   " }, f.jeton)).status, 400)
  assert.equal((await call("PUT", "/foyer", {}, f.jeton)).status, 400)
  assert.equal((await call("GET", "/moi", undefined, f.jeton)).body.foyer.nom, "Ancien nom")
})

// Le banc de qualité : 12 foyers fictifs × 4 semaines, proposées puis validées par l'API sur un catalogue figé, sans réseau ni modèle.
// Les mesures bloquantes sont à zéro ; les autres sont écrites dans banc/reference.tsv, relu en revue.
// Réécrire la référence après un changement voulu : BANC_ECRIRE=1 node --test server/banc.test.ts
// Pas couvert : l'allergène écrit seulement dans un texte (nom, description, étape, rangement).
import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import { readFileSync, writeFileSync } from "node:fs"
import { before, test } from "node:test"
import { PGlite } from "@electric-sql/pglite"
import { createApp, loadData } from "./app.ts"
import { FOYERS, type FoyerDuBanc } from "./banc/foyers.ts"
import { manquements, suivies, type Banc, type Manquements, type Semaine } from "./banc/mesures.ts"
import { RECETTES } from "./banc/recettes.ts"
import { migrate, type Db } from "./db.ts"
import { ajouterAuCatalogue } from "./partage.ts"

// la semaine des fêtes et la 53e semaine de l'année
const SEMAINES = ["2026-W50", "2026-W51", "2026-W52", "2026-W53"]
const REFERENCE = new URL("banc/reference.tsv", import.meta.url)
const data = { ...loadData(new URL("..", import.meta.url)), catalog: JSON.parse(readFileSync(new URL("banc/ingredients.json", import.meta.url), "utf8")) }
const banc: Banc = { catalogue: data.catalog, reference: data.reference, recettes: RECETTES }

const manques: Manquements = { allergene: [], regime: [], limite: [], repas: [] }
const lignes: Record<string, string | number>[] = []

async function base(): Promise<Db> {
  const pg = new PGlite()
  const db: Db = { query: async (text, params = []) => (await pg.query(text, params)).rows as any, exec: async (text) => void (await pg.exec(text)) }
  await migrate(db)
  // l'ordre des recettes et de la sélection vient de cree_le : une horloge de compteur évite les égalités départagées par des uuid tirés au sort
  await db.exec(`create sequence banc_ordre;
    alter table recettes alter column cree_le set default timestamptz '2026-01-01' + nextval('banc_ordre') * interval '1 second';
    alter table propositions alter column cree_le set default timestamptz '2026-01-01' + nextval('banc_ordre') * interval '1 second'`)
  // à goûts égaux la proposition puise dans l'ordre d'ajout : mêlé par empreinte du nom, pour que viandes et poissons sortent aussi
  const empreinte = (nom: string) => createHash("sha256").update(nom).digest("hex")
  for (const { equipement, ...recette } of RECETTES.toSorted((a, b) => empreinte(a.nom).localeCompare(empreinte(b.nom)))) {
    const ajout = await ajouterAuCatalogue(db, data, recette, { saisons: [], equipement, cle: null })
    assert.equal(ajout.statut, "verifiee", recette.nom)
  }
  return db
}

type Appel = (method: string, path: string, body?: unknown) => Promise<{ status: number; body: any }>

function client(app: ReturnType<typeof createApp>) {
  const session = { jeton: "" }
  const appel: Appel = async (method, path, body) => {
    const headers = { "content-type": "application/json", authorization: `Bearer ${session.jeton}` }
    const res = await app.request(path, { method, headers, body: JSON.stringify(body) })
    return { status: res.status, body: await res.json() }
  }
  const ok = async (method: string, path: string, body?: unknown) => {
    const r = await appel(method, path, body)
    assert.ok(r.status < 300, `${method} ${path} → ${r.status} ${JSON.stringify(r.body)}`)
    return r.body
  }
  return { session, appel, ok }
}
type Client = ReturnType<typeof client>

async function inscrire({ session, ok }: Client, foyer: FoyerDuBanc) {
  const cree = await ok("POST", "/foyers", { nom: foyer.nom, membre: foyer.membres[0].nom })
  session.jeton = cree.jeton
  const ids = new Map<string, string>()
  for (const [i, m] of foyer.membres.entries()) {
    const fiche = { nom: m.nom, profil: m.profil, preferences: { exclus: m.exclus ?? [] } }
    const { id } = i ? await ok("POST", "/membres", fiche) : await ok("PUT", `/membres/${cree.membre.id}`, fiche)
    ids.set(id, m.nom)
  }
  const { reglages } = await ok("PUT", "/foyer/reglages", { anti_repetition_semaines: 2, ...foyer.reglages })
  return { ids, reglages }
}

// un plat proposé passe au soir de ce jour, comme un membre le ferait avant de valider : le premier dont l'aperçu garde tous les repas
// (le choix d'un soir peut en découvrir un, l'aperçu le montre et la proposition n'y peut rien)
async function cuisinerUnSoir({ ok }: Client, semaine: string, proposee: any, jour: number) {
  for (const { recette, portions } of proposee.propositions.filter((p: any) => p.portions > 0)) {
    const { apercu } = await ok("PUT", `/semaines/${semaine}/recettes/${recette.id}`, { portions, jour })
    if (!apercu.couverts.manquants.length) return
    await ok("PUT", `/semaines/${semaine}/recettes/${recette.id}`, { portions, jour: null })
  }
  assert.fail(`${semaine} : aucun plat ne peut passer au soir du jour ${jour} sans découvrir un repas`)
}

// la semaine proposée puis validée, ou pourquoi elle ne l'est pas
async function valider(c: Client, foyer: FoyerDuBanc, semaine: string) {
  const proposee = await c.appel("POST", `/semaines/${semaine}/proposer`)
  if (proposee.status !== 200) return { refus: `aucune semaine proposée (${proposee.body.erreurs})` }
  if (foyer.soir) await cuisinerUnSoir(c, semaine, proposee.body, foyer.soir)
  const plan = await c.appel("POST", `/semaines/${semaine}/plan`)
  return plan.status === 200 ? { menu: plan.body.menu, rapport: plan.body.rapport } : { refus: `plan refusé (${plan.body.erreurs})` }
}

function noter(foyer: FoyerDuBanc, semaine: string, s: Semaine) {
  for (const [mesure, xs] of Object.entries(manquements(banc, foyer, s))) manques[mesure as keyof Manquements].push(...xs.map((x: string) => `${foyer.nom}, ${semaine}, ${x}`))
}

async function jouer(app: ReturnType<typeof createApp>, foyer: FoyerDuBanc) {
  const c = client(app)
  const { ids, reglages } = await inscrire(c, foyer)
  const semaines: Semaine[] = []
  for (const semaine of SEMAINES) {
    const { refus, ...validee } = await valider(c, foyer, semaine)
    if (refus) {
      manques.repas.push(`${foyer.nom}, ${semaine} : ${refus}`)
      continue
    }
    const s = { ...validee, ids } as Semaine
    semaines.push(s)
    noter(foyer, semaine, s)
  }
  lignes.push({ foyer: foyer.nom, ...suivies(banc, reglages.budget_max, reglages.session_max_min, semaines) })
}

before(async () => {
  const app = createApp({ db: await base(), data, now: () => new Date("2026-09-01T08:00:00Z") })
  for (const foyer of FOYERS) await jouer(app, foyer)
})

const zero = (xs: string[]) => assert.equal(xs.length, 0, `${xs.length} cas :\n${xs.slice(0, 15).join("\n")}`)

test("banc : aucun allergène servi à la personne qui y est allergique", () => zero(manques.allergene))
test("banc : aucun régime ni exclusion servi à la mauvaise personne", () => zero(manques.regime))
test("banc : aucune portion servie après sa date limite", () => zero(manques.limite))
test("banc : tous les repas demandés sont couverts", () => zero(manques.repas))

// une colonne par foyer : un changement se lit ligne par ligne, mesure par mesure
const tableau = () => {
  const mesures = Object.keys(lignes[0])
  return `${mesures.map((m) => [m, ...lignes.map((l) => l[m])].join("\t")).join("\n")}\n`
}

test("banc : les mesures suivies sont celles de la référence", () => {
  if (process.env.BANC_ECRIRE) writeFileSync(REFERENCE, tableau())
  assert.equal(tableau(), readFileSync(REFERENCE, "utf8"), "mesures changées : relire l'écart puis BANC_ECRIRE=1 node --test server/banc.test.ts")
})

import { http } from "../bc/messages/http.ts"
import { randomInt } from "node:crypto"
import type { Hono } from "hono"
import { z } from "zod"
import { besoins } from "../bc/planning.ts"
import type { Foyers } from "./contexte.ts"
import { hash, HttpError, newJeton, parse, problemesZod, union } from "./http.ts"
import type { Env } from "./http.ts"
import { deconnecterAssistants } from "./oauth.ts"
import { garderAllergies } from "./presences.ts"
import { DEFAULT_REGLAGES, Personne, Preferences, Reglages, text } from "./schemas.ts"

const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
// ponytail: collision de code ignorée (32^8 combinaisons), la contrainte unique la rendrait visible
export const codeInvitation = () => Array.from({ length: 8 }, () => CODE_CHARS[randomInt(CODE_CHARS.length)]).join("")
// un code se dicte : « 7tuk 9d6t » ou « 7TUK-9D6T » valent 7TUK9D6T
const Code = text.transform((s) => s.toUpperCase().replace(/[\s-]/g, ""))

// Créer un foyer ou le rejoindre : avant le contrôle du jeton
// Un foyer tout neuf et sa première fiche ; compte : celui de la personne qui le crée depuis un autre foyer
export async function creerFoyer({ db, addMember }: Foyers, membre: string, nom = `Foyer de ${membre}`, compte: string | null = null) {
  const [foyer] = await db.query<{ id: string; nom: string; code: string }>("insert into foyers (nom, code, reglages) values ($1, $2, $3::text::jsonb) returning id, nom, code", [
    nom,
    codeInvitation(),
    JSON.stringify(DEFAULT_REGLAGES),
  ])
  return { foyer, ...(await addMember(foyer.id, membre, compte)) }
}

export function routesFoyers(app: Hono<Env>, foyers: Foyers) {
  const { db, addMember, evenement, foyerParCode } = foyers
  app.post("/foyers", async (c) => {
    const body = await parse(c.req, z.object({ nom: text.optional(), membre: text }))
    return c.json(await creerFoyer(foyers, body.membre, body.nom), 201)
  })

  // Avant de rejoindre, on dit qui on est : une personne déjà déclarée, ou une nouvelle.
  app.post("/foyers/personnes", async (c) => {
    const foyer = await foyerParCode((await parse(c.req, z.object({ code: Code }))).code)
    const membres = await db.query("select id, nom, jeton_hash is not null as telephone, profil->'part' as part from membres where foyer_id = $1 order by rang", [foyer.id])
    return c.json({ foyer: { nom: foyer.nom }, membres })
  })

  // Réclamer une personne lui donne un nouveau jeton : son ancien téléphone est déconnecté, et revenir ne crée pas de doublon.
  // La fiche réclamée quitte son compte : le code d'un foyer n'ouvre jamais les autres foyers de la personne.
  app.post("/foyers/rejoindre", async (c) => {
    const body = await parse(c.req, z.object({ code: Code, nom: text.optional(), membre: z.uuid().optional() }))
    const foyer = await foyerParCode(body.code)
    if (body.membre) {
      const jeton = newJeton()
      const [membre] = await db.query<{ id: string; nom: string }>("update membres set jeton_hash = $1, compte = null where id = $2 and foyer_id = $3 returning id, nom", [hash(jeton), body.membre, foyer.id])
      if (!membre) throw new HttpError(404, [http.membre()])
      // l'assistant de son ancien téléphone part avec lui
      await deconnecterAssistants(db, membre.id)
      await evenement(foyer.id, membre.nom, "reclame")
      return c.json({ foyer, membre, jeton }, 201)
    }
    if (!body.nom) throw new HttpError(400, [http.nomPrenom()])
    const nouveau = await addMember(foyer.id, body.nom)
    await evenement(foyer.id, body.nom, "rejoint")
    return c.json({ foyer, ...nouveau }, 201)
  })
}

// Son profil, les personnes du foyer et ses réglages
export function routesMembres(app: Hono<Env>, { db, evenement, foyerOf, fiches, mangeurs, modifier }: Foyers) {
  app.get("/moi", async (c) => {
    const m = c.get("membre")
    // postgres.js rend les bigint en texte : l'identifiant reste un nombre
    const evenements = await db.query("select id::int as id, membre, type, details, cree_le from evenements where foyer_id = $1 order by id desc limit 30", [m.foyer_id])
    return c.json({
      membre: { id: m.id, nom: m.nom, preferences: m.preferences, profil: m.profil, telephone: true },
      foyer: { ...(await foyerOf(m)), objectif: besoins(await mangeurs(m.foyer_id)).objectif },
      membres: await fiches(m),
      evenements,
    })
  })

  // Une personne sans téléphone (enfant, conjoint pas encore inscrit) : le foyer la déclare, elle pourra se réclamer plus tard.
  app.post("/membres", async (c) => {
    const m = c.get("membre")
    const body = await parse(c.req, Personne.extend({ nom: text }))
    const [{ id }] = await db.query<{ id: string }>("insert into membres (foyer_id, nom) values ($1, $2) returning id", [m.foyer_id, body.nom])
    await modifier(id, body)
    await evenement(m.foyer_id, m.nom, "ajoute", { nom: body.nom })
    return c.json((await fiches(m, id))[0], 201)
  })

  app.put("/membres/:id", async (c) => {
    const m = c.get("membre")
    const id = c.req.param("id")
    const [fiche] = z.uuid().safeParse(id).success ? await fiches(m, id) : []
    if (!fiche) throw new HttpError(404, [http.membre()])
    if (!fiche.modifiable) throw new HttpError(403, [http.profilPropre()])
    const body = await parse(c.req, Personne)
    await garderAllergies(db, id, body)
    await modifier(id, body)
    return c.json((await fiches(m, id))[0])
  })

  app.delete("/membres/:id", async (c) => {
    const id = c.req.param("id")
    const me = c.get("membre")
    const [fiche] = z.uuid().safeParse(id).success ? await fiches(me, id) : []
    if (!fiche?.retirable) throw new HttpError(404, [http.membre()])
    await db.query("delete from membres where id = $1", [fiche.id])
    if (fiche.id === me.id) await evenement(me.foyer_id, me.nom, "quitte")
    else await evenement(me.foyer_id, me.nom, "retire", { nom: fiche.nom })
    return c.body(null, 204)
  })

  // Le profil reste dans le foyer : on revient en le réclamant avec le code d'invitation.
  app.post("/moi/deconnexion", async (c) => {
    const m = c.get("membre")
    await db.query("update membres set jeton_hash = null where id = $1", [m.id])
    // un téléphone perdu ou prêté : ses assistants perdent l'accès avec lui
    await deconnecterAssistants(db, m.id)
    await evenement(m.foyer_id, m.nom, "deconnecte")
    return c.body(null, 204)
  })

  // Suppression du compte exigée par le Play Store : le foyer emporte en cascade membres, recettes, semaines et courses.
  app.delete("/foyer", async (c) => {
    await db.query("delete from foyers where id = $1", [c.get("membre").foyer_id])
    return c.body(null, 204)
  })

  app.put("/moi/preferences", async (c) => {
    const preferences = await parse(c.req, Preferences)
    await modifier(c.get("membre").id, { preferences })
    return c.json({ preferences })
  })

  app.put("/foyer/reglages", async (c) => {
    const m = c.get("membre")
    const partial = await parse(c.req, Reglages.partial())
    const foyer = await foyerOf(m)
    const merged = Reglages.safeParse({ ...foyer.reglages, ...partial })
    if (!merged.success) throw new HttpError(400, problemesZod(Reglages, { ...foyer.reglages, ...partial }, merged.error))
    await db.query("update foyers set reglages = $1::text::jsonb where id = $2", [JSON.stringify(merged.data), foyer.id])
    // seules les valeurs changées se racontent, et la fin de l'accueil ne regarde que celui qui le remplit
    const cles = Object.entries(partial)
      .filter(([k, v]) => k !== "pret" && JSON.stringify(v) !== JSON.stringify(foyer.reglages[k as keyof Reglages]))
      .map(([k]) => k)
    if (cles.length) {
      // l'enregistrement automatique envoie les réglages un à un : une rafale du même membre ne fait qu'un événement
      const [dernier] = await db.query<{ id: number; type: string; membre: string; details: { cles: string[] }; recent: boolean }>(
        "select id::int as id, type, membre, details, cree_le > now() - interval '10 minutes' as recent from evenements where foyer_id = $1 order by id desc limit 1",
        [foyer.id],
      )
      if (dernier?.type === "reglages" && dernier.membre === m.nom && dernier.recent)
        await db.query("update evenements set details = $1::text::jsonb, cree_le = now() where id = $2", [JSON.stringify({ cles: union([dernier.details.cles, cles]) }), dernier.id])
      else await evenement(foyer.id, m.nom, "reglages", { cles })
    }
    return c.json({ reglages: merged.data })
  })

  app.put("/foyer", async (c) => {
    const m = c.get("membre")
    const { nom } = await parse(c.req, z.object({ nom: text }))
    await db.query("update foyers set nom = $1 where id = $2", [nom, m.foyer_id])
    await evenement(m.foyer_id, m.nom, "renomme", { nom })
    return c.json({ nom })
  })

  app.post("/foyer/code", async (c) => {
    const m = c.get("membre")
    const code = codeInvitation()
    await db.query("update foyers set code = $1 where id = $2", [code, m.foyer_id])
    await evenement(m.foyer_id, m.nom, "code")
    return c.json({ code })
  })
}

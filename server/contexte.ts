import { http } from "../bc/messages/http.ts"
import { createHash } from "node:crypto"
import { debutDuPlan } from "../bc/calendrier.ts"
import { DAY } from "../bc/commun.ts"
import { besoins, planifier } from "../bc/planning.ts"
import { ecarts, ecartsRecette } from "../bc/regimes.ts"
import type { Catalog, Mangeur, Reference } from "../bc/types.ts"
import type { CiqualFood } from "../scripts/ciqual.ts"
import type { Db } from "./db.ts"
import { hash, HttpError, newJeton } from "./http.ts"
import type { Membre } from "./http.ts"
import type { RecetteChoisie as Choix, Personne, Preferences, Profil, Recette, Reglages } from "./schemas.ts"
import type { z } from "zod"

export type AppData = { catalog: Catalog; reference: Reference; ciqual: Record<string, CiqualFood>; co2: Record<string, number> }

export type Options = {
  db: Db
  data: AppData
  icons?: string
  releases?: string
  // horloge injectable : la semaine en cours n'est servie qu'à partir du prochain repas
  now?: () => Date
}
export type Dependances = Options & { now: () => Date }

// Ce que les routes partagent sur le foyer : membres, convives et contexte du plan d'une semaine
export function foyerServices(deps: Dependances) {
  const { db, data, now } = deps
  // compte : la personne qui a déjà une fiche ailleurs (server/comptes.ts)
  const addMember = async (foyerId: string, nom: string, compte: string | null = null) => {
    const jeton = newJeton()
    const [m] = await db.query<{ id: string; nom: string }>("insert into membres (foyer_id, nom, jeton_hash, compte) values ($1, $2, $3, $4) returning id, nom", [foyerId, nom, hash(jeton), compte])
    return { membre: m, jeton }
  }

  const evenement = (foyerId: string, membre: string, type: string, details: object = {}) =>
    db.query("insert into evenements (foyer_id, membre, type, details) values ($1, $2, $3, $4::text::jsonb)", [foyerId, membre, type, JSON.stringify(details)])

  const foyerParCode = async (code: string) => {
    const [foyer] = await db.query<{ id: string; nom: string; code: string }>("select id, nom, code from foyers where code = $1", [code])
    if (!foyer) throw new HttpError(404, [http.codeInvitation()])
    return foyer
  }

  const foyerOf = async (m: Membre) => (await db.query<{ id: string; nom: string; code: string; reglages: Reglages }>("select id, nom, code, reglages from foyers where id = $1", [m.foyer_id]))[0]

  // On modifie son profil et ceux des personnes sans téléphone ; on retire en plus quelqu'un arrivé après soi : un intrus arrivé en dernier ne peut pas évincer la famille.
  const fiches = (me: Membre, id: string | null = null) =>
    db.query<{ id: string; nom: string; modifiable: boolean; retirable: boolean }>(
      `select id, nom, preferences, profil, jeton_hash is not null as telephone, (id = $2 or jeton_hash is null) as modifiable,
         (id = $2 or jeton_hash is null or rang > (select rang from membres where id = $2)) as retirable
       from membres where foyer_id = $1 and ($3::uuid is null or id = $3) order by rang`,
      [me.foyer_id, me.id, id],
    )

  // Les personnes qui mangent au moins un repas préparé, chacune pour sa part et à ses repas, sauf les jours off du foyer
  const mangeurs = async (foyerId: string): Promise<Mangeur[]> =>
    (
      await db.query<{ id: string; nom: string; profil: Profil; preferences: Preferences; off: number[] | null }>(
        "select m.id, m.nom, m.profil, m.preferences, f.reglages->'jours_off' as off from membres m join foyers f on f.id = m.foyer_id where m.foyer_id = $1 order by m.rang",
        [foyerId],
      )
    )
      .map((x) => ({ ...x, profil: { ...x.profil, repas: x.profil.repas.map((r, i) => (x.off?.includes(Math.floor(i / 2) + 1) ? null : r)) } }))
      .filter((x) => x.profil.repas.some((r) => r !== null))
      .map(({ id, nom, profil, preferences }) => ({
        id,
        nom,
        regime: profil.regime,
        sans_porc: profil.sans_porc,
        allergenes: profil.allergenes,
        exclus: preferences.exclus,
        a_eviter: preferences.a_eviter,
        part: profil.part,
        repas: profil.repas,
        micro_ondes: profil.micro_ondes,
      }))
  // une recette qui porte un allergène du foyer, ou que personne ne peut manger, n'est ni enregistrée ni présélectionnée
  const personneNePeut = (r: Recette, convives: Mangeur[]) => convives.length > 0 && convives.every((p) => ecarts(r.ingredients, [p], data.catalog).some((e) => e.type === "exclu"))
  const mangeable = (r: Recette, convives: Mangeur[]) => !ecartsRecette(r, convives, data.catalog).some((e) => e.type === "allergene") && !personneNePeut(r, convives)

  // Le premier créneau à servir : le prochain repas pas encore passé à Paris (midi passé à 14 h, soir à 21 h), 0 avant le jour 1 du plan, 14 une fois le plan fini
  const debutDe = (semaine: string, depart: number) => {
    const t = Object.fromEntries(
      new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Paris", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", hourCycle: "h23" }).formatToParts(now()).map((x) => [x.type, x.value]),
    )
    const jours = Math.round((Date.UTC(+t.year, +t.month - 1, +t.day) - debutDuPlan(semaine, depart).getTime()) / DAY)
    if (jours < 0) return 0
    return Math.min(14, jours * 2 + (+t.hour >= 21 ? 2 : +t.hour >= 14 ? 1 : 0))
  }

  // Tout ce dont le plan d'une semaine dépend : qui mange, quand, à partir de quel repas ; le plan commence le lendemain de la session (depart, 1 lundi … 7 dimanche)
  const contexte = async (m: Membre, semaine: string) => {
    const foyer = await foyerOf(m)
    const convives = await mangeurs(m.foyer_id)
    const depart = (foyer.reglages.jour_session % 7) + 1
    const debut = debutDe(semaine, depart)
    const signature = createHash("sha256")
      // sans jour off, la signature reste celle des plans d'avant : ils ne passent pas pour changés
      .update(JSON.stringify([foyer.reglages.jour_session, ...(foyer.reglages.jours_off.length ? [[...foyer.reglages.jours_off].sort()] : []), convives.map((p) => [p.id, p.part, p.repas, p.regime, p.sans_porc, p.exclus, p.allergenes, p.micro_ondes])]))
      .digest("hex")
      .slice(0, 16)
    return { foyer, convives, debut, depart, signature, ...besoins(convives, debut, depart) }
  }
  type Contexte = Awaited<ReturnType<typeof contexte>>
  const planifie = (ctx: Contexte, semaine: string, choix: Choix[]) =>
    planifier({ semaine, budget: ctx.foyer.reglages.budget_max, choix, personnes: ctx.convives, debut: ctx.debut, depart: ctx.depart, catalogue: data.catalog })

  const modifier = (id: string, p: z.infer<typeof Personne>) =>
    db.query("update membres set nom = coalesce($2, nom), profil = profil || $3::text::jsonb, preferences = preferences || $4::text::jsonb where id = $1", [
      id,
      p.nom ?? null,
      JSON.stringify(p.profil ?? {}),
      JSON.stringify(p.preferences ?? {}),
    ])

  return { addMember, evenement, foyerParCode, foyerOf, fiches, mangeurs, personneNePeut, mangeable, contexte, planifie, modifier }
}
export type Foyers = Dependances & ReturnType<typeof foyerServices>
export type ContexteSemaine = Awaited<ReturnType<Foyers["contexte"]>>

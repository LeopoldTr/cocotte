import { http } from "../bc/messages/http.ts"
import { createHash } from "node:crypto"
import { jonction } from "../bc/jonction.ts"
import type { Precedente } from "../bc/jonction.ts"
import { besoins, planifier } from "../bc/planning.ts"
import { entame } from "../bc/passe.ts"
import { jourUn } from "../bc/semaine.ts"
import { ecarts, ecartsRecette } from "../bc/regimes.ts"
import { budgetDuPlan, convivesDe, jourIci, premierCreneau, premierServi, prochainCreneau, repasDe } from "../bc/sejours.ts"
import type { Habitue } from "../bc/sejours.ts"
import type { Catalog, Mangeur, Menu, Reference } from "../bc/types.ts"
import type { CiqualFood } from "../scripts/ciqual.ts"
import type { Db } from "./db.ts"
import { hash, HttpError, newJeton } from "./http.ts"
import type { Membre } from "./http.ts"
import { COLONNES_SEJOUR, lireSejour, sejoursAilleurs } from "./presences.ts"
import type { LigneSejour } from "./presences.ts"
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

  // sejour : ses dates, null pour une maison
  const foyerOf = async (m: Membre) => {
    const [f] = await db.query<LigneSejour & { id: string; nom: string; code: string; reglages: Reglages }>(`select f.id, f.nom, f.code, f.reglages, ${COLONNES_SEJOUR} from foyers f where f.id = $1`, [m.foyer_id])
    return { id: f.id, nom: f.nom, code: f.code, reglages: f.reglages, sejour: lireSejour(f.id, f) }
  }

  // On modifie son profil et ceux des personnes sans téléphone ; on retire en plus quelqu'un arrivé après soi : un intrus arrivé en dernier ne peut pas évincer la famille.
  const fiches = (me: Membre, id: string | null = null) =>
    db.query<{ id: string; nom: string; modifiable: boolean; retirable: boolean }>(
      `select id, nom, preferences, profil, suit is not null as suit, jeton_hash is not null as telephone, (id = $2 or jeton_hash is null) as modifiable,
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
  // les mêmes, avec les séjours qui les retiennent ailleurs
  const habitues = async (foyerId: string): Promise<Habitue[]> => {
    const [ms, ailleurs, [f]] = await Promise.all([mangeurs(foyerId), sejoursAilleurs(db, foyerId), db.query<LigneSejour>(`select ${COLONNES_SEJOUR} from foyers f where f.id = $1`, [foyerId])])
    const ici = lireSejour(foyerId, f)
    return ms.map((m) => ({ ...m, presence: { ici, ailleurs: ailleurs.get(m.id) ?? [] } }))
  }
  // une recette qui porte un allergène du foyer, ou que personne ne peut manger, n'est ni enregistrée ni présélectionnée
  const personneNePeut = (r: Recette, convives: Mangeur[]) => convives.some((p) => p.repas.some(Boolean)) && convives.filter((p) => p.repas.some(Boolean)).every((p) => ecarts(r.ingredients, [p], data.catalog).some((e) => e.type === "exclu"))
  const mangeable = (r: Recette, convives: Mangeur[]) => !ecartsRecette(r, convives, data.catalog).some((e) => e.type === "allergene") && !personneNePeut(r, convives)

  // chacune de ces personnes peut manger la recette
  const mangeablePar = (convives: Mangeur[]) => (r: Pick<Recette, "ingredients">, ids: string[]) => !ecarts(r.ingredients, convives.filter((p) => ids.includes(p.id)), data.catalog).some((e) => e.type === "exclu" || e.type === "allergene")

  // Le premier créneau à servir : le prochain repas pas encore passé, 0 avant le jour 1 du plan, 14 une fois le plan fini
  const debutDe = (prochain: number, semaine: string, depart: number) => Math.min(14, Math.max(0, prochain - premierCreneau(semaine, depart)))

  // la maison se compte à l'heure de Paris, un séjour à celle du téléphone qui le regarde
  const momentDe = (sejour: object | null, m: Membre) => {
    const decalage = sejour ? m.decalage : undefined
    return { prochain: prochainCreneau(now(), decalage), aujourdhui: jourIci(now(), decalage) }
  }

  // une maison vide en début de semaine ne se sert qu'au retour ; un séjour part de son jour d'arrivée, cuisiné la veille
  const debutServi = (hs: Habitue[], prochain: number, semaine: string, depart: number, sejour: object | null) => {
    const debut = debutDe(prochain, semaine, depart)
    const servi = premierServi(hs, semaine, depart, debut)
    return sejour && servi < 2 ? debut : servi
  }

  // Le jour 1 du plan : le lendemain de la session ; une semaine déjà entamée garde le sien, un nouveau jour de session vaut pour les suivantes
  const departDe = async (foyerId: string, semaine: string, jourSession: number, prochain: number) => {
    const semaines = await db.query<{ depart: number; plats: Menu["plats"] }>("select coalesce((menu->>'depart')::int, 1) as depart, menu->'plats' as plats from semaines where foyer_id = $1 and semaine = $2 and menu is not null", [foyerId, semaine])
    return semaines.find((w) => entame(w.plats, prochain - premierCreneau(semaine, w.depart)))?.depart ?? (jourSession % 7) + 1
  }

  // Les premiers jours encore au plan d'avant (dejaPrevu : le créneau où il finit) ne se servent pas deux fois.
  // Le jour de cuisine pas encore passé, on cuisine bien ce jour-là, pas la veille du premier repas
  const apresLePrecedent = (servi: number, dejaPrevu: number, session: boolean) => ({ debut: Math.max(servi, dejaPrevu), en_session: session && dejaPrevu >= servi })

  // le dernier plan validé avant cette semaine : ses jours restent les siens
  const precedenteDe = async (foyerId: string, semaine: string) =>
    (await db.query<Precedente>("select semaine, coalesce((menu->>'depart')::int, 1) as depart from semaines where foyer_id = $1 and semaine < $2 and menu is not null order by semaine desc limit 1", [foyerId, semaine]))[0]

  // Tout ce dont le plan d'une semaine dépend : qui mange, quand, à partir de quel repas ; le plan commence le lendemain de la session (depart, 1 lundi … 7 dimanche)
  const contexte = async (m: Membre, semaine: string) => {
    const [foyer, hs, precedente] = await Promise.all([foyerOf(m), habitues(m.foyer_id), precedenteDe(m.foyer_id, semaine)])
    const { prochain, aujourdhui } = momentDe(foyer.sejour, m)
    const depart = await departDe(m.foyer_id, semaine, foyer.reglages.jour_session, prochain)
    const convives = convivesDe(hs, semaine, depart)
    const servi = debutServi(hs, prochain, semaine, depart, foyer.sejour)
    const { debut, en_session } = apresLePrecedent(servi, jonction(precedente, semaine, depart, hs, prochain).deja_prevus * 2, aujourdhui < jourUn(semaine, depart))
    const signature = createHash("sha256")
      // sans jour off, la signature reste celle des plans d'avant : ils ne passent pas pour changés
      .update(JSON.stringify([foyer.reglages.jour_session, ...(foyer.reglages.jours_off.length ? [[...foyer.reglages.jours_off].sort()] : []), convives.map((p) => [p.id, p.part, p.repas, p.regime, p.sans_porc, p.exclus, p.allergenes, p.micro_ondes])]))
      .digest("hex")
      .slice(0, 16)
    const besoin = besoins(convives, debut, depart)
    // tout le monde est ailleurs : rien à cuisiner ; un foyer sans absence garde l'objectif d'avant, 1 au moins
    const personne = besoin.creneaux === 0 && besoins(hs, debutDe(prochain, semaine, depart), depart).creneaux > 0
    return { foyer, budget: budgetDuPlan(foyer.reglages.budget_max, foyer.sejour), habitues: hs, convives, prochain, aujourdhui, precedente, debut, en_session, depart, signature, ...besoin, ...(personne ? { objectif: 0 } : {}), personne }
  }
  type Contexte = Awaited<ReturnType<typeof contexte>>
  const planifie = (ctx: Contexte, semaine: string, choix: Choix[]) =>
    planifier({ semaine, budget: ctx.budget, choix, personnes: ctx.convives, debut: ctx.debut, en_session: ctx.en_session, depart: ctx.depart, catalogue: data.catalog })

  // Le profil d'une personne, et dans la même écriture celui de ses fiches de séjours pas encore finis : une allergie ajoutée à la maison y arrive.
  // Fini à Paris, il peut rester un repas à prendre plus à l'ouest : l'allergie arrive encore un jour. Un séjour annulé suit aussi : il peut reprendre. Ce que la fiche du séjour a en propre (une allergie dite sur place, ses repas) reste.
  const modifier = (id: string, p: z.infer<typeof Personne>) => {
    const prochain = repasDe(prochainCreneau(now()) - 2)
    return db.query(
      `with avant as (select id, profil, preferences from membres where id = $1 for update),
       apres as (update membres m set nom = coalesce($2, m.nom), profil = avant.profil || $3::text::jsonb, preferences = avant.preferences || $4::text::jsonb
         from avant where m.id = avant.id returning m.id, m.profil, m.preferences)
       update membres c set
         profil = c.profil || ($3::text::jsonb - 'repas') || jsonb_build_object('allergenes', liste_suivie(c.profil->'allergenes', avant.profil->'allergenes', apres.profil->'allergenes')),
         preferences = c.preferences || jsonb_build_object(
           'exclus', liste_suivie(c.preferences->'exclus', avant.preferences->'exclus', apres.preferences->'exclus'),
           'a_eviter', liste_suivie(c.preferences->'a_eviter', avant.preferences->'a_eviter', apres.preferences->'a_eviter'),
           'aime', liste_suivie(c.preferences->'aime', avant.preferences->'aime', apres.preferences->'aime'))
       from avant, apres, foyers f where c.suit = apres.id and f.id = c.foyer_id and (f.fin > $5::date or (f.fin = $5::date and (f.fin_moment = 'soir' or $6 = 'midi')))`,
      [id, p.nom ?? null, JSON.stringify(p.profil ?? {}), JSON.stringify(p.preferences ?? {}), prochain.jour, prochain.moment],
    )
  }

  return { addMember, evenement, foyerParCode, foyerOf, fiches, mangeurs, habitues, momentDe, personneNePeut, mangeable, mangeablePar, contexte, planifie, modifier }
}
export type Foyers = Dependances & ReturnType<typeof foyerServices>
export type ContexteSemaine = Awaited<ReturnType<Foyers["contexte"]>>

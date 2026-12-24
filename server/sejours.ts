import type { Hono } from "hono"
import { z } from "zod"
import { http } from "../bc/messages/http.ts"
import { sejours as msg } from "../bc/messages/sejours.ts"
import { rendre } from "../bc/messages.ts"
import type { Langue } from "../bc/messages.ts"
import { besoins } from "../bc/planning.ts"
import { creneauDe, etatDe, prochainCreneau, repasBudgetes, seChevauchent, sejourDu, sessionDuSejour } from "../bc/sejours.ts"
import type { Dates } from "../bc/sejours.ts"
import type { Menu } from "../bc/types.ts"
import { relier } from "./comptes.ts"
import { codeInvitation } from "./foyers.ts"
import { hash, HttpError, membreDuTelephone, newJeton, parse } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { COLONNES_SEJOUR, lireSejour } from "./presences.ts"
import type { LigneSejour } from "./presences.ts"
import { Personne, PROFIL_SEJOUR, text } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

const Repas = z.object({ jour: z.iso.date(), moment: z.enum(["midi", "soir"]) })
export const DatesSejour = z.object({ debut: Repas, fin: Repas })
// membres : ceux de la maison qui partent, tous par défaut, et toujours celui qui prévoit
export const NouveauSejour = DatesSejour.extend({ nom: text, membres: z.array(z.uuid()).max(50).optional(), invites: z.array(Personne.extend({ nom: text })).max(30).default([]) })
// personnes : à qui correspond chaque fiche du séjour dans la maison (un foyer déjà relié à qui l'on donne des dates)
const Dater = DatesSejour.extend({ nom: text.optional(), personnes: z.array(z.object({ membre: z.uuid(), source: z.uuid() })).max(50).default([]) })

const JOURS_MAX = 92
// la cuisine et les courses de là-bas ne sont pas celles de la maison
const LA_BAS = { equipement: [], contenants: "", lieu: "", jours_off: [], jour_courses: null, lieu_courses: null, congelateur: null, pret: true }

// Prévoir, dater et annuler des séjours, pour l'app comme pour l'assistant
export function sejourServices(s: Semaines) {
  const { db, now, foyerOf, mangeurs, evenement, contexte, changementsDe } = s

  const verifierDates = (m: Membre, d: Dates) => {
    if (creneauDe(d.fin) < creneauDe(d.debut)) throw new HttpError(400, [msg.finAvantDebut()])
    if (creneauDe(d.fin) - creneauDe(d.debut) >= JOURS_MAX * 2) throw new HttpError(400, [msg.tropLong()])
    if (creneauDe(d.fin) < prochainCreneau(now(), m.decalage)) throw new HttpError(400, [msg.dejaPasse()])
  }

  // Tous les foyers de la personne, celui-ci compris, du plus ancien au plus récent ; seul un compte partagé en ouvre un autre
  const espaces = async (m: Membre) => {
    const rows = await db.query<LigneSejour & { id: string; nom: string; code: string; membre: string; personnes: string[] }>(
      `select f.id, f.nom, f.code, a.id as membre, ${COLONNES_SEJOUR}, (select json_agg(x.nom order by x.rang) from membres x where x.foyer_id = f.id) as personnes
       from membres moi join membres a on a.id = moi.id or a.compte = moi.compte join foyers f on f.id = a.foyer_id where moi.id = $1 order by f.cree_le, f.id`,
      [m.id],
    )
    const prochain = prochainCreneau(now(), m.decalage)
    return rows.map(({ id, nom, code, membre, personnes, ...l }) => {
      const lu = lireSejour(id, l)
      return { id, nom, code, membre, personnes, sejour: lu && { debut: lu.debut, fin: lu.fin, etat: etatDe(lu, prochain) } }
    })
  }
  type Espace = Awaited<ReturnType<typeof espaces>>[number]
  const datesValables = ({ id, sejour }: Espace) => (sejour && sejour.etat !== "annule" ? [{ id, ...sejour }] : [])

  // Le foyer du prochain repas : le séjour en cours, sinon la maison (celle affichée, ou la plus ancienne)
  const applique = (es: Espace[], { foyer_id: ici, decalage }: Membre) => {
    const enCours = es.find((e) => e.id === sejourDu(es.flatMap(datesValables), prochainCreneau(now(), decalage))?.id)
    const maisons = es.filter((e) => !e.sejour)
    const [choisi] = [enCours, maisons.find((e) => e.id === ici), maisons[0]].filter((e) => e !== undefined)
    return choisi?.id ?? ici
  }

  // qui, parmi ceux du séjour, est déjà attendu ailleurs à ces dates ; le nom de l'autre séjour n'est dit qu'à ceux qui y sont
  const chevauchements = async (m: Membre, foyerId: string, d: Dates) => {
    const miens = new Map((await espaces(m)).map((e) => [e.id, e.nom]))
    return (await s.habitues(foyerId)).flatMap((h) => h.presence.ailleurs.filter((x) => seChevauchent(x, d)).map((x) => ({ qui: h.nom, nom: miens.get(x.id) ?? null, debut: x.debut, fin: x.fin })))
  }

  // Un budget à la mesure de la tablée et des repas pris sur place : celui de la maison, par portion
  const budgetSejour = async (m: Membre, budget: number, parts: number, repas: number) => {
    const maison = besoins(await mangeurs(m.foyer_id)).objectif
    return Math.max(10, Math.round((budget * parts * repas) / maison / 5) * 5)
  }

  const ceuxQuiPartent = async (m: Membre, voulus?: string[]) => {
    const ici = await db.query<{ id: string; part: number }>("select id, (profil->>'part')::float8 as part from membres where foyer_id = $1", [m.foyer_id])
    if (voulus?.some((id) => !ici.some((x) => x.id === id))) throw new HttpError(404, [http.membre()])
    return ici.filter((x) => !voulus || x.id === m.id || voulus.includes(x.id))
  }

  const creer = async (m: Membre, body: z.infer<typeof NouveauSejour>) => {
    const maison = await foyerOf(m)
    if (maison.sejour) throw new HttpError(409, [msg.depuisLaMaison()])
    verifierDates(m, body)
    const partants = await ceuxQuiPartent(m, body.membres)
    const invites = body.invites.map((p) => ({ nom: p.nom, profil: { ...PROFIL_SEJOUR, ...p.profil }, preferences: { exclus: [], a_eviter: [], aime: [], notes: "", ...p.preferences } }))
    const parts = [...partants.map((x) => x.part), ...invites.map((x) => x.profil.part)].reduce((a, b) => a + b, 0)
    const reglages = {
      ...maison.reglages,
      budget_max: await budgetSejour(m, maison.reglages.budget_max, parts, repasBudgetes(body)),
      jour_session: sessionDuSejour(body),
      ...LA_BAS,
    }
    const jeton = newJeton()
    // une seule écriture : jamais un séjour sans ses personnes ni leurs allergies ; un compte n'ouvre le séjour qu'à qui a un téléphone
    const [r] = await db.query<{ foyer: string; membre: string }>(
      `with f as (insert into foyers (nom, code, reglages, debut, debut_moment, fin, fin_moment) values ($1, $2, $3::text::jsonb, $4::date, $5, $6::date, $7) returning id),
       comptes as (update membres set compte = coalesce(compte, gen_random_uuid()) where id = any($8::uuid[]) and jeton_hash is not null returning id, compte),
       partis as (insert into membres (foyer_id, nom, profil, preferences, suit, compte, jeton_hash)
         select f.id, h.nom, h.profil || jsonb_build_object('repas', $9::text::jsonb), h.preferences, h.id, coalesce(c.compte, h.compte), case when h.id = $10 then $11 end
         from f, membres h left join comptes c on c.id = h.id where h.id = any($8::uuid[]) order by h.rang returning id, suit),
       invites as (insert into membres (foyer_id, nom, profil, preferences) select f.id, x->>'nom', x->'profil', x->'preferences' from f, jsonb_array_elements($12::text::jsonb) x)
       select f.id as foyer, p.id as membre from f, partis p where p.suit = $10`,
      [body.nom, codeInvitation(), JSON.stringify(reglages), body.debut.jour, body.debut.moment, body.fin.jour, body.fin.moment, partants.map((x) => x.id), JSON.stringify(PROFIL_SEJOUR.repas), m.id, hash(jeton), JSON.stringify(invites)],
    )
    await evenement(m.foyer_id, m.nom, "sejour", { nom: body.nom, debut: body.debut.jour, fin: body.fin.jour })
    const [foyer] = await db.query("select id, nom, code from foyers where id = $1", [r.foyer])
    return { foyer: { ...foyer, sejour: { debut: body.debut, fin: body.fin } }, membre: { id: r.membre, nom: m.nom }, jeton, chevauche: await chevauchements(m, r.foyer, body) }
  }

  // La fiche du séjour suit celle de la maison : son profil, et l'union des allergies et des « ne mange pas » des deux
  const suivre = (membre: string, source: string) =>
    db.query(
      `update membres c set suit = h.id, profil = c.profil || (h.profil - 'repas') || jsonb_build_object('allergenes', liste_suivie(c.profil->'allergenes', '[]', h.profil->'allergenes')),
         preferences = c.preferences || jsonb_build_object('exclus', liste_suivie(c.preferences->'exclus', '[]', h.preferences->'exclus'), 'a_eviter', liste_suivie(c.preferences->'a_eviter', '[]', h.preferences->'a_eviter'))
       from membres h where c.id = $1 and h.id = $2`,
      [membre, source],
    )

  // Entre un séjour et une maison, la fiche du séjour suit l'autre ; celle qui suit déjà quelqu'un ne change pas
  const suivreSaMaison = async (a: Membre, b: Membre) => {
    const [paire] = await db.query<{ la: string; maison: string }>(
      `select x.id as la, y.id as maison from membres x join foyers f on f.id = x.foyer_id and f.debut is not null, membres y join foyers g on g.id = y.foyer_id and g.debut is null
       where x.suit is null and x.id = any($1::uuid[]) and y.id = any($1::uuid[])`,
      [[a.id, b.id]],
    )
    if (paire) await suivre(paire.la, paire.maison)
  }

  // les personnes des maisons où celui qui demande a une fiche : les seules qu'une fiche de séjour peut suivre
  const desMaisons = (m: Membre) =>
    db.query<{ id: string; nom: string; foyer: string; foyer_id: string; compte: string | null }>(
      `select h.id, h.nom, f.nom as foyer, f.id as foyer_id, h.compte from membres moi join membres a on a.compte = moi.compte and a.id <> moi.id join foyers f on f.id = a.foyer_id and f.debut is null
       join membres h on h.foyer_id = f.id where moi.id = $1 order by f.cree_le, h.rang`,
      [m.id],
    )

  // Chaque fiche du séjour et celle qu'elle suit : ceux que l'on désigne, et soi-même par son compte ; déjà suivie, elle est relue
  const associer = async (m: Membre, personnes: { membre: string; source: string }[]) => {
    const ici = await db.query<{ id: string; suit: string | null; compte: string | null }>("select id, suit, compte from membres where foyer_id = $1 order by rang", [m.foyer_id])
    const sources = await desMaisons(m)
    const designees = new Map(personnes.map((p) => [p.membre, p.source]))
    if (personnes.some((p) => !ici.some((x) => x.id === p.membre) || !sources.some((x) => x.id === p.source))) throw new HttpError(404, [http.membre()])
    const parCompte = new Map(sources.filter((h) => h.compte).map((h) => [h.compte, h.id]))
    const liens = ici.flatMap((x) => [designees.get(x.id), x.suit, parCompte.get(x.compte)].filter((source) => typeof source === "string").slice(0, 1).map((source) => ({ membre: x.id, source })))
    if (new Set(liens.map((l) => l.source)).size < liens.length) throw new HttpError(409, [msg.dejaRelie()])
    // un seul enregistrement par fiche, et aucun compte : le téléphone qui tient une fiche du séjour n'ouvre jamais la maison
    for (const l of liens) await suivre(l.membre, l.source)
  }

  // Les semaines validées que ce séjour change, ici et dans les maisons de la personne : elles le disent, elles ne bougent pas
  const semainesChangees = async (m: Membre, langue: Langue) => {
    const miens = (await espaces(m)).filter((e) => e.id === m.foyer_id || !e.sejour)
    const parFoyer = await Promise.all(
      miens.map(async (e) => {
        const la = { ...m, id: e.membre, foyer_id: e.id }
        const semaines = await db.query<{ semaine: string; menu: Menu }>("select semaine, menu from semaines where foyer_id = $1 and menu is not null order by semaine desc limit 15", [e.id])
        const vues = await Promise.all(semaines.reverse().map(async (w) => ({ foyer: { id: e.id, nom: e.nom }, semaine: w.semaine, textes: changementsDe(w.menu, await contexte(la, w.semaine)).flatMap((x) => rendre(x.textes, langue)) })))
        return vues.filter((x) => x.textes.length)
      }),
    )
    return parFoyer.flat()
  }

  const resultat = async (m: Membre, langue: Langue) => {
    const { sejour } = await foyerOf(m)
    return { sejour, chevauche: sejour && !sejour.annule ? await chevauchements(m, m.foyer_id, sejour) : [], changements: await semainesChangees(m, langue) }
  }

  // une première fois, ce foyer devient un séjour : il faut une maison où revenir, et que personne n'en parte
  const peutEtreDate = async (m: Membre) => {
    if ((await db.query("select 1 from membres c join membres h on h.id = c.suit where h.foyer_id = $1 limit 1", [m.foyer_id])).length) throw new HttpError(409, [msg.estUneMaison()])
    if (!(await espaces(m)).some((e) => e.id !== m.foyer_id && !e.sejour)) throw new HttpError(409, [msg.pasDeMaison()])
  }

  // Donner ou changer les dates ; un séjour annulé reprend. Le jour 1 du plan ne suit l'arrivée que tant que rien n'est choisi.
  const dater = async (m: Membre, body: z.infer<typeof Dater>, langue: Langue) => {
    verifierDates(m, body)
    const { sejour: avant } = await foyerOf(m)
    if (!avant) await peutEtreDate(m)
    // plus de repas ou moins : le budget suit, au même prix par repas
    const budget = avant ? repasBudgetes(body) / repasBudgetes(avant) : 1
    await associer(m, body.personnes)
    await db.query(
      `update foyers f set nom = coalesce($2, nom), debut = $3::date, debut_moment = $4, fin = $5::date, fin_moment = $6, annule_le = null,
         reglages = (case when exists (select 1 from semaines w left join propositions p on p.semaine_id = w.id where w.foyer_id = f.id and (w.menu is not null or p.portions > 0))
           then reglages else reglages || jsonb_build_object('jour_session', $7::int) end)
           || case when $8::float8 = 1 then '{}'::jsonb else jsonb_build_object('budget_max', greatest(10, round((reglages->>'budget_max')::float8 * $8::float8 / 5) * 5)) end where id = $1`,
      [m.foyer_id, body.nom ?? null, body.debut.jour, body.debut.moment, body.fin.jour, body.fin.moment, sessionDuSejour(body), budget],
    )
    await evenement(m.foyer_id, m.nom, "dates", { debut: body.debut.jour, fin: body.fin.jour })
    return resultat(m, langue)
  }

  // Annulé, il reste lisible et tout le monde est de nouveau attendu à la maison
  const annuler = async (m: Membre, langue: Langue) => {
    const [ok] = await db.query("update foyers set annule_le = coalesce(annule_le, now()) where id = $1 and debut is not null returning id", [m.foyer_id])
    if (!ok) throw new HttpError(409, [msg.pasUnSejour()])
    await evenement(m.foyer_id, m.nom, "annule")
    return resultat(m, langue)
  }

  return { espaces, applique, creer, dater, annuler, suivreSaMaison, desMaisons }
}
export type Sejours = ReturnType<typeof sejourServices>

export function routesSejours(app: Hono<Env>, s: Semaines, sejours: Sejours) {
  const { db } = s
  const { espaces, applique, creer, dater, annuler, suivreSaMaison, desMaisons } = sejours

  // les autres foyers de la personne ; ici : celui de ce jeton ; applique : celui de son prochain repas
  app.get("/moi/espaces", async (c) => {
    const m = c.get("membre")
    const tous = await espaces(m)
    const vus = tous.map(({ membre: _, ...e }) => e)
    return c.json({ espaces: vus.filter((e) => e.id !== m.foyer_id), ici: vus.find((e) => e.id === m.foyer_id), applique: applique(tous, m) })
  })

  app.post("/moi/sejours", async (c) => c.json(await creer(c.get("membre"), await parse(c.req, NouveauSejour)), 201))
  app.put("/foyer/sejour", async (c) => c.json(await dater(c.get("membre"), await parse(c.req, Dater), c.get("langue"))))
  app.post("/foyer/sejour/annuler", async (c) => c.json(await annuler(c.get("membre"), c.get("langue"))))

  // de quoi dater un foyer déjà relié : les personnes de ses maisons, à associer aux fiches d'ici
  app.get("/foyer/sejour", async (c) => {
    const m = c.get("membre")
    return c.json({ sejour: (await s.foyerOf(m)).sejour, maison: (await desMaisons(m)).map(({ compte: _, ...p }) => p) })
  })

  // la même personne aurait deux fiches dans un même foyer
  const enDouble = async (a: Membre, b: Membre) =>
    a.foyer_id === b.foyer_id ||
    (
      await db.query(
        "select 1 from membres a join membres b on b.id = $2 and a.id = $1 join membres x on (x.compte = b.compte and x.foyer_id = a.foyer_id and x.id <> a.id) or (x.compte = a.compte and x.foyer_id = b.foyer_id and x.id <> b.id) limit 1",
        [a.id, b.id],
      )
    ).length > 0

  // Un téléphone qui tient les jetons de deux fiches prouve qu'elles sont à la même personne : un invité relie le séjour à sa maison
  app.post("/moi/espaces/relier", async (c) => {
    const m = c.get("membre")
    const autre = await membreDuTelephone(db, (await parse(c.req, z.object({ jeton: text }))).jeton)
    if (!autre) throw new HttpError(404, [http.foyer()])
    if (await enDouble(m, autre)) throw new HttpError(409, [msg.dejaRelie()])
    await relier(db, m.id, autre.id)
    await suivreSaMaison(m, autre)
    return c.json({ espaces: (await espaces(m)).filter((e) => e.id !== m.foyer_id).map(({ membre: _, ...e }) => e) })
  })
}

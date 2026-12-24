import { z } from "zod"
import { decalerSemaine, mondayOf } from "../bc/calendrier.ts"
import { cuissonsAuMicroOndesT } from "../bc/cuisson.ts"
import { repartir } from "../bc/planning.ts"
import { saison } from "../bc/saisons.ts"
import { ecarts } from "../bc/regimes.ts"
import { msgCheck as msg } from "../bc/messages/check.ts"
import { http } from "../bc/messages/http.ts"
import { deuxPoints, rendre, t } from "../bc/messages.ts"
import type { Langue, Texte } from "../bc/messages.ts"
import { enClairDans, erreur } from "../bc/problemes.ts"
import type { Probleme } from "../bc/problemes.ts"
import { menuErrors } from "../bc/schema.ts"
import type { Menu } from "../bc/types.ts"
import type { ContexteSemaine as Contexte } from "./contexte.ts"
import { besoinsPrompt, contraintes, retours, userPrompt } from "./consignes.ts"
import { HttpError, problemesZod } from "./http.ts"
import type { Membre } from "./http.ts"
import { exigerQuelquun } from "./presences.ts"
import { Recette } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// une étape qui nomme une ligne écartée du plan à blanc, dans sa propre recette : la ligne est déjà reprochée
const sansMentionDe = <R extends { warnings: Probleme[] }>(ecartees: { nom: string; cle: string }[], r: R): R => ({
  ...r,
  warnings: r.warnings.filter((w) => !ecartees.some((e) => w.texte.includes(`(${e.nom}) mentionne ${e.cle},`))),
})

// Ce que la rédaction des recettes d'une semaine partage, quel que soit le rédacteur : le brief du foyer, le contrôle des recettes rédigées, leur enregistrement en idées
export function redactionServices(s: Semaines) {
  const { db, data, contexte, planifie, personneNePeut, mangeable, examinerRecette, summary, recipeView, moisDuFoyer, ensureWeek, weekView, verify, verifier, menusRecents, bloquantes } = s

  // tout ce que le rédacteur doit savoir du foyer pour cette semaine, en clair
  const brief = async (m: Membre, semaine: string, demande: { nombre?: number; consigne: string }) => {
    await ensureWeek(m, semaine)
    const week = await weekView(m, semaine)
    const ctx = await contexte(m, semaine)
    exigerQuelquun(ctx)
    const nombre = demande.nombre ?? Math.min(7, Math.ceil(ctx.objectif / 5))
    const { foyer, objectif } = ctx
    // les restes de la semaine d'avant, d'après son rapport : seulement ce que le foyer a coché comme acheté, un plan n'est pas des courses faites
    const [precedente] = await db.query<{ menu: Menu; achetes: string[] }>(
      `select s.menu, coalesce(array_agg(c.nom) filter (where c.coche), '{}') as achetes
       from semaines s left join courses_cochees c on c.semaine_id = s.id where s.foyer_id = $1 and s.semaine = $2 and s.menu is not null group by s.id`,
      [m.foyer_id, decalerSemaine(semaine, -1)],
    )
    const achete = (texte: string) => precedente.achetes.some((nom) => texte.startsWith(`${nom} : `))
    const restes =
      precedente && menuErrors(precedente.menu).length === 0
        ? (await verify(m, precedente.menu)).warnings.filter((w) => w.code === "reste" && achete(w.texte)).map((w) => w.texte)
        : []
    const membres = await db.query("select nom, preferences, profil from membres where foyer_id = $1 order by rang", [m.foyer_id])
    const recentes = await menusRecents(m.foyer_id, semaine, foyer.reglages.anti_repetition_semaines)
    const connues = await db.query<{ nom: string; notes: { note: string; retour: string }[] }>(
      `select r.contenu->>'nom' as nom, coalesce(json_agg(json_build_object('note', n.note, 'retour', n.retour)) filter (where n.note is not null), '[]') as notes
       from recettes r left join notes n on n.recette_id = r.id where r.foyer_id = $1 group by r.id order by r.cree_le desc limit 100`,
      [m.foyer_id],
    )
    const texte = userPrompt({
      nombre,
      semaine,
      saison: saison(data.catalog, mondayOf(semaine).getUTCMonth() + 1, foyer.reglages.pays),
      consigne: demande.consigne,
      ecartees: week.ecartees,
      restes,
      repas: ctx.creneaux,
      portions: objectif,
      budget: foyer.reglages.budget_max,
      reglages: (({ equipement, lieu_courses, jours_off, jour_courses, pret, pays, ...r }) => r)(foyer.reglages),
      equipement: foyer.reglages.equipement,
      lieu_courses: foyer.reglages.lieu_courses,
      contraintes: contraintes(ctx.convives, data.catalog),
      besoins: besoinsPrompt(ctx.convives, ctx.debut, ctx.depart),
      membres,
      deja_proposees: week.propositions.map((p) => p.recette.nom),
      recentes: recentes.flatMap((w) => w.plats.map((p) => p.nom)),
      recettes_du_foyer: connues,
      catalogue: Object.keys(data.catalog),
    })
    return { week, ctx, nombre, texte, recentes: recentes.flatMap((w) => w.plats.map((p) => p.id)) }
  }

  // qui ne peut pas manger la recette, et pourquoi
  const qui = (r: Recette, convives: Contexte["convives"]): Texte => {
    const raisons = ecarts(r.ingredients, convives, data.catalog).flatMap((x) => (x.type === "exclu" ? [t(`${x.qui} ${x.motif.fr}`, `${x.qui} ${x.motif.en}`)] : []))
    const uniques = [...new Map(raisons.map((x) => [x.fr, x])).values()]
    return t(uniques.map((x) => x.fr).join(", "), uniques.map((x) => x.en).join(", "))
  }

  // Une recette invalide (ingrédient introuvable, unité impossible) est écartée et signalée ; les autres passent un plan à blanc, l'objectif de portions partagé entre elles.
  const examiner = async (m: Membre, ctx: Contexte, semaine: string, raw: unknown, nombre: number, langue: Langue = "fr") => {
    const problemes: string[] = []
    const recettes: Recette[] = []
    const aBlanc: Recette[] = []
    const ecartees: { nom: string; cle: string }[] = []
    const liste = z.object({ recettes: z.array(z.unknown()) }).safeParse(raw)
    if (!liste.success) problemes.push(http.reponseForme()[langue])
    const brutes = liste.success ? liste.data.recettes.slice(0, nombre) : []
    if (liste.success && brutes.length < nombre) problemes.push(http.reponseNombre(brutes.length, nombre)[langue])
    for (const r of brutes) {
      const parsed = Recette.safeParse(r)
      if (!parsed.success) {
        const nom = z.object({ nom: z.string() }).safeParse(r).data?.nom ?? http.recetteSans()[langue]
        problemes.push(deuxPoints(langue, nom, rendre(problemesZod(Recette, r, parsed.error, ""), langue).join(" ; ")))
        continue
      }
      // une recette fautive passe quand même le plan à blanc, sans ses lignes fautives : tout est signalé dès le premier contrôle
      const { recette, erreurs, ecartes } = examinerRecette(parsed.data)
      ecartees.push(...ecartes.map((cle) => ({ nom: recette.nom, cle })))
      const fautes = rendre([...cuissonsAuMicroOndesT(parsed.data), ...erreurs], langue)
      if (fautes.length) problemes.push(deuxPoints(langue, parsed.data.nom, fautes.join(" ; ")))
      else recettes.push(recette)
      if (recette.ingredients.length) aBlanc.push(recette)
    }
    const parts = repartir(ctx.objectif, Math.max(1, aBlanc.length), ctx.pas)
    if (aBlanc.length) problemes.push(...retours(sansMentionDe(ecartees, await verify(m, planifie(ctx, semaine, aBlanc.map((r, i) => ({ ...r, id: `r${i}`, choisies: parts[i] }))))), langue))
    for (const r of recettes)
      if (personneNePeut(r, ctx.convives))
        problemes.push(enClairDans(erreur("exclu", msg.personneNePeut(r.nom, qui(r, ctx.convives))), langue))
    const sures = recettes.filter((r) => mangeable(r, ctx.convives))
    return { recettes: sures, ecartees: brutes.length - sures.length, problemes }
  }

  // Les recettes rédigées arrivent sans auteur et sans portions : elles attendent qu'on les choisisse, sauf la première fois où la semaine est préremplie.
  const enregistrer = async (m: Membre, ctx: Contexte, week: { id: string; semaine: string; propositions: unknown[] }, recettes: Recette[], recentes: string[]) => {
    const creees = []
    const nouvelles: { id: string; contenu: Recette }[] = []
    const mois = await moisDuFoyer(m, mondayOf(week.semaine))
    for (const contenu of recettes) {
      const [row] = await db.query("insert into recettes (foyer_id, contenu) values ($1, $2::text::jsonb) returning id", [m.foyer_id, JSON.stringify(contenu)])
      await db.query("insert into propositions (semaine_id, recette_id) values ($1, $2)", [week.id, row.id])
      nouvelles.push({ id: row.id, contenu })
      creees.push(recipeView({ id: row.id, auteur: null, contenu }, { mois }))
    }
    // relu juste avant : pendant la rédaction, quelqu'un a pu choisir une recette, on ne l'écrase pas
    const choisies = await db.query("select 1 from propositions where semaine_id = $1 and portions > 0 limit 1", [week.id])
    if (week.propositions.length === 0 && choisies.length === 0) await preremplir(m, ctx, week, nouvelles, recentes)
    return creees
  }

  // La première rédaction arrive déjà choisie : des recettes aimées (au plus la moitié), puis des nouvelles, dans le budget, sans erreur à corriger et sans repas oublié.
  // On retire la plus chère tant que ça ne passe pas ; rien ne passe → la semaine reste à choisir.
  const preremplir = async (m: Membre, ctx: Contexte, week: { id: string; semaine: string }, nouvelles: { id: string; contenu: Recette }[], recentes: string[]) => {
    const { objectif, pas, convives } = ctx
    const budget = ctx.foyer.reglages.budget_max
    const aimees = await db.query<{ id: string; contenu: Recette }>(
      `select r.id, r.contenu from recettes r join notes n on n.recette_id = r.id where r.foyer_id = $1
       group by r.id having bool_or(n.note = 'top') and not bool_or(n.note = 'bof') order by max(n.semaine)`,
      [m.foyer_id],
    )
    const candidates = [
      ...aimees.filter((r) => !recentes.includes(r.id) && mangeable(r.contenu, convives)).slice(0, Math.floor(nouvelles.length / 2)),
      ...nouvelles,
    ].slice(0, Math.min(nouvelles.length, Math.max(1, Math.floor(objectif / pas))))
    const verifie = await verifier(m, week.semaine)
    const cout = (r: { id: string; contenu: Recette }) => summary(r.id, r.contenu).cout_portion
    for (let ids = candidates; ids.length; ) {
      const parts = repartir(objectif, ids.length, pas)
      const choix = ids.map((r, i) => ({ ...r.contenu, id: r.id, choisies: parts[i] }))
      const menu = planifie(ctx, week.semaine, choix)
      const r = verifie(menu)
      if (r.paid <= budget && bloquantes(r.errors).length === 0 && menu.non_couverts?.length === 0) {
        for (const c of choix)
          await db.query(
            "insert into propositions (semaine_id, recette_id, portions) values ($1, $2, $3) on conflict (semaine_id, recette_id) do update set portions = excluded.portions",
            [week.id, c.id, c.choisies],
          )
        return
      }
      const chere = ids.reduce((a, b) => (cout(b) > cout(a) ? b : a))
      ids = ids.filter((x) => x !== chere)
    }
  }

  return { brief, examiner, enregistrer }
}

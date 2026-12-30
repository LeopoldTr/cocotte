import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js"
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js"
import { z } from "zod"
import { mcp as msg } from "../bc/messages/mcp.ts"
import { mcpSejours as msgSejours } from "../bc/messages/mcp-sejours.ts"
import type { Langue } from "../bc/messages.ts"
import { nomDuJourT } from "../bc/calendrier.ts"
import { allergique } from "../bc/regimes.ts"
import { DAYS, norm } from "../bc/commun.ts"
import { HttpError } from "./http.ts"
import type { Membre } from "./http.ts"
import { valider } from "./plan.ts"
import { Foyer } from "./mcp-sejours.ts"
import { long, WEEK } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

export const Semaine = z.string().regex(WEEK, "format AAAA-Wss attendu").optional().describe("semaine ISO AAAA-Wss, par défaut celle que prépare l'application")
// lundi … dimanche, dans l'ordre des jours de la semaine (1 … 7)
const SEMAINE = DAYS.slice(1) as [string, ...string[]]
const JourCuisson = z
  .enum(SEMAINE)
  .nullable()
  .optional()
  .describe(
    "jour où la recette est cuisinée le soir même au lieu de la session de batch cooking (vacances, séjour à plusieurs, on cuisine chaque soir) : servie à ce dîner puis aux repas suivants, jamais avant, sa conservation comptée depuis ce jour. Seulement quand le foyer a dit quel soir il la cuisine ; null la remet dans la session, absent garde le jour actuel",
  )
const SemaineApp = z.string().regex(WEEK, "format AAAA-Wss attendu").optional().describe("semaine ISO AAAA-Wss, par défaut la semaine que cible l'application, que son menu soit validé ou non")

// un foyer allergique l'entend à chaque réponse : le contrôle ne voit pas tout
export const rappelAllergies = (personnes: Parameters<typeof allergique>[0], langue: Langue) => (allergique(personnes) ? [msg.rappelAllergies()[langue]] : [])

type Reponse = Awaited<ReturnType<Semaines["weekResponse"]>>
type Pour = (foyer?: string) => Promise<{ m: Membre; semaineApp: (semaine?: string) => Promise<string> }>
type Contexte = { s: Semaines; pour: Pour; langue: Langue; sauf: (f: () => Promise<CallToolResult>) => Promise<CallToolResult> }

const texte = (...parties: string[]): CallToolResult => ({ content: [{ type: "text", text: parties.join("\n") }] })
const lignes = (titre: string, xs: string[]) => (xs.length ? [titre, ...xs.map((x) => `- ${x}`)] : [])

// ce qui bloque la validation, puis les soirs de cuisson mal choisis, qui ne la bloquent pas
const aRevoir = (a: Reponse["apercu"], langue: Langue) =>
  a ? [...lignes(msg.bloquantes()[langue], a.erreurs.map((e) => e.texte)), ...lignes(msg.soirs()[langue], a.alertes.map((e) => e.texte))] : []

// la semaine telle que l'application l'affiche : idées et portions, objectif, aperçu du coût et des repas couverts, erreurs bloquantes
function resume(r: Reponse, langue: Langue) {
  const a = r.apercu
  return [
    msg.semaineVue(r.semaine, r.menu !== null, r.objectif, r.portions)[langue],
    ...(r.propositions.length ? lignes(msg.idees()[langue], r.propositions.map((p) => `${etiquette(p)} : ${msg.portions(p.portions)[langue]}${p.jour ? msg.cuisineeLeSoir(nomDuJourT({ depart: 1 }, p.jour))[langue] : ""}`)) : [msg.aucuneIdee()[langue]]),
    a ? msg.apercu(a.cout, r.budget, a.couverts.servis, a.couverts.total)[langue] : msg.aucunApercu()[langue],
    ...aRevoir(a, langue),
    ...presence(r, langue),
    ...conservation(r, langue),
  ].join("\n")
}

// qui manque, ce qui a changé depuis la validation, et ce qui reste au frigo quand tout le monde part
function presence(r: Reponse, langue: Langue) {
  const absents = [...new Set(r.absents.flatMap((x) => x.noms))]
  const d = r.avant_depart
  return [
    ...(absents.length ? [msgSejours.absences(absents)[langue]] : []),
    ...lignes(msgSejours.changements()[langue], r.changements.flatMap((x) => x.textes)),
    ...(d ? lignes(msgSejours.avantDepart(d.depart)[langue], [...d.plats.map((p) => msgSejours.plat(p.nom, p.parts, p.jusqu_au)[langue]), ...d.articles.map((x) => msgSejours.article(x.nom, x.jusqu_au)[langue])]) : []),
  ]
}

// comme la liste de courses de l'application : ce qui attendra les courses du jour, et les dates d'emballage trop courtes
function conservation(r: Reponse, langue: Langue) {
  if (!r.rapport) return []
  const tard = r.rapport.courses.filter((x) => !x.se_garde && !x.cuisson_avant_courses)
  const avant = r.rapport.courses.filter((x) => x.cuisson_avant_courses)
  const quand = (x: (typeof tard)[number]) => (x.achats.length > 1 ? msg.enPlusieursFois(x.nom, x.achats) : msg.des(x.nom, x.acheter_des ?? ""))
  return [
    ...(tard.length || avant.length ? lignes(msg.plusTard(r.date_courses)[langue], tard.map((x) => quand(x)[langue])) : [msg.toutDAvance(r.date_courses)[langue]]),
    ...lignes(msg.avantCourses(r.date_courses)[langue], avant.map((x) => msg.cuisineAvant(x.nom, x.cuisson_avant_courses ?? "")[langue])),
    ...lignes(msg.peremptionCourte()[langue], r.cochees.filter((x) => x.peremption_courte).map((x) => `${x.nom} (${x.peremption})`)),
  ]
}

const court = (p: { recette: { id: string } }) => p.recette.id.slice(0, 8).toLowerCase()
const etiquette = (p: { recette: { id: string; nom: string } }) => `${p.recette.nom} [${court(p)}]`
// l'identifiant seul, entre crochets ou non, ou l'étiquette complète telle que voir_semaine l'affiche
const designe = (p: { recette: { id: string; nom: string } }, n: string) => {
  const q = n.trim().toLowerCase()
  return [court(p), `[${court(p)}]`].includes(q) || q.endsWith(` [${court(p)}]`) || norm(p.recette.nom) === norm(n)
}

// les outils qui changent le choix et le plan d'une semaine, appelant les mêmes services que les routes de l'application
export function outilsSemaine(serveur: McpServer, { s, pour, langue, sauf }: Contexte) {
  const { weekView, weekResponse, ensureWeek, fixerPortions, soirsFiges, ecarterIdee } = s
  const reponse = async (m: Membre, semaine: string) => weekResponse(m, await weekView(m, semaine), langue)
  const resumer = async (m: Membre, r: Reponse) => [msgSejours.dansLeFoyer((await s.foyerOf(m)).nom)[langue], resume(r, langue), ...rappelAllergies(await s.mangeurs(m.foyer_id), langue)].join("\n")

  // une idée par son nom ou son identifiant : ambiguë, elle est refusée ; inconnue, undefined
  const trouver = (week: Awaited<ReturnType<typeof weekView>>, n: string) => {
    const idees = week.propositions.filter((p) => designe(p, n))
    if (idees.length > 1) throw new HttpError(422, [msg.nomAmbigu(idees.map(etiquette))])
    return idees[0]
  }

  // les idées de la semaine retrouvées, tout ou rien, une fois chacune : un nom inconnu est refusé avec les idées disponibles
  const parNoms = (week: Awaited<ReturnType<typeof weekView>>, noms: string[]) => {
    const trouvees = noms.map((n) => trouver(week, n))
    const inconnus = noms.filter((_, i) => !trouvees[i])
    if (inconnus.length) throw new HttpError(422, [msg.nomInconnu(inconnus, week.propositions.map(etiquette))])
    return [...new Map(trouvees.flatMap((p) => (p ? [[p.recette.id, p] as const] : []))).values()]
  }

  serveur.registerTool(
    "voir_semaine",
    {
      title: "Voir la semaine",
      description: "L'état d'une semaine comme l'application l'affiche : idées (nom et identifiant entre crochets, que les autres outils acceptent), portions choisies et soir de cuisson s'il y en a un, objectif de portions, menu validé ou non, aperçu (coût face au budget, repas couverts, erreurs bloquantes) ; menu validé, les articles à acheter plus tard que la date des courses parce qu'ils ne tiendraient pas jusqu'au jour où ils sont cuisinés, et les dates de péremption lues avant ce jour.",
      inputSchema: { foyer: Foyer, semaine: SemaineApp },
      annotations: { readOnlyHint: true },
    },
    ({ foyer, semaine }) => sauf(async () => {
      const { m, semaineApp } = await pour(foyer)
      return texte(await resumer(m, await weekResponse(m, await ensureWeek(m, await semaineApp(semaine)), langue)))
    }),
  )

  serveur.registerTool(
    "choisir_recettes",
    {
      title: "Choisir des recettes",
      description:
        "Fixe les portions d'idées de la semaine, désignées par leur nom ou leur identifiant (celui que voir_semaine affiche entre crochets) : 0 retire la recette de la sélection sans la retirer des idées. jour fixe le soir où le foyer la cuisine quand il ne fait pas tout en une session (séjour où l'on cuisine chaque soir pour le dîner et le déjeuner du lendemain) ; sans jour, elle est préparée à la session comme d'habitude. Marche aussi sur une semaine dont le menu est validé (le plan reste à refaire avec planifier_semaine). Renvoie l'aperçu à jour.",
      inputSchema: { foyer: Foyer, semaine: SemaineApp, choix: z.array(z.object({ nom: z.string().min(1).max(200), portions: z.number().int().min(0).max(40), jour: JourCuisson })).min(1).max(20) },
      annotations: { idempotentHint: true },
    },
    ({ foyer, semaine, choix }) => sauf(async () => {
      const { m, semaineApp } = await pour(foyer)
      const week = await ensureWeek(m, await semaineApp(semaine))
      const jour = (j: string | null | undefined) => (j == null ? j : SEMAINE.indexOf(j) + 1)
      // un même nom désigné deux fois : le dernier choix l'emporte
      const portions = new Map(choix.flatMap((c) => parNoms(week, [c.nom]).map((p) => [p.recette.id, c] as const)))
      await soirsFiges(m, week.menu, new Map([...portions].map(([id, c]) => [id, jour(c.jour)])))
      for (const [id, c] of portions) await fixerPortions(m, week.id, id, c.portions, jour(c.jour))
      return texte(msg.choisiesMaj(portions.size)[langue], await resumer(m, await reponse(m, week.semaine)))
    }),
  )

  serveur.registerTool(
    "ecarter_recettes",
    {
      title: "Écarter des recettes",
      description: "Retire des idées de la semaine, désignées par leur nom ou leur identifiant (celui que voir_semaine affiche entre crochets) ; la raison nourrit le brief des prochaines semaines. Les recettes restent dans la bibliothèque.",
      inputSchema: { foyer: Foyer, semaine: SemaineApp, noms: z.array(z.string().min(1).max(200)).min(1).max(20), raison: long.optional().describe("pourquoi le foyer n'en veut pas") },
    },
    ({ foyer, semaine, noms, raison }) => sauf(async () => {
      const { m, semaineApp } = await pour(foyer)
      const week = await weekView(m, await semaineApp(semaine))
      const idees = parNoms(week, noms)
      for (const p of idees) await ecarterIdee(week.id, { id: p.recette.id, nom: p.recette.nom }, raison ?? "")
      return texte(msg.ecarteesMaj(idees.map((p) => p.recette.nom))[langue], await resumer(m, await reponse(m, week.semaine)))
    }),
  )

  serveur.registerTool(
    "planifier_semaine",
    {
      title: "Planifier la semaine",
      description:
        "Valide le menu de la semaine à partir des recettes choisies, ou le refait si la semaine est déjà validée : le menu est remplacé ; les étapes cochées et les repas échangés des plats gardés sont conservés. Si la sélection n'a pas changé, rien n'est touché. Refusé si aucune recette n'est choisie.",
      inputSchema: { foyer: Foyer, semaine: SemaineApp },
    },
    ({ foyer, semaine }) => sauf(async () => {
      const { m, semaineApp } = await pour(foyer)
      const week = await ensureWeek(m, await semaineApp(semaine))
      const { inchange, ...r } = await valider(s, m, week, langue)
      return texte((inchange ? msg.planInchange() : msg.planFait(week.menu !== null))[langue], await resumer(m, r))
    }),
  )
}

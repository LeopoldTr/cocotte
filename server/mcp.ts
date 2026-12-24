import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { mcp as msg } from "../bc/messages/mcp.ts"
import { rendre } from "../bc/messages.ts"
import type { Langue } from "../bc/messages.ts"
import { z } from "zod"
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js"
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js"
import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js"
import { decalerSemaine } from "../bc/calendrier.ts"
import { has, norm } from "../bc/commun.ts"
import { semaineAPreparer } from "../bc/sejours.ts"
import { consignesEnvies, Envie, etiqueter } from "./envies.ts"
import { SYSTEM } from "./consignes.ts"
import { HttpError, membreDuTelephone } from "./http.ts"
import { membreAssistant, metadonneesRessource } from "./oauth.ts"
import type { Env, Membre } from "./http.ts"
import { ecrireBrouillon, fusionner, lireBrouillon, nomsAbsents, parNoms } from "./brouillon.ts"
import { redactionServices } from "./redaction.ts"
import { Foyer, foyerVise, outilsSejours } from "./mcp-sejours.ts"
import { outilsSemaine, rappelAllergies, Semaine } from "./mcp-semaine.ts"
import { long, Recette } from "./schemas.ts"
import type { Sejours } from "./sejours.ts"
import type { Semaines } from "./semaines.ts"

// les consignes restent en français ; l'assistant parle à l'utilisateur dans la langue de celui-ci, les recettes restent en français
const LANGUE_UTILISATEUR = "Parle à l'utilisateur dans sa langue (celle de ses messages), même si ces consignes sont en français ; les recettes, elles, restent rédigées en français avec les noms du catalogue."

const INSTRUCTIONS = [
  "Batch cooking d'un foyer : tu rédiges les recettes de sa semaine, l'application les contrôle, les planifie et fait les courses.",
  "Commence par brief_semaine, rédige les recettes en suivant ses consignes, passe-les à verifier_recettes et corrige tout ce qu'il signale en ne renvoyant que les recettes corrigées, puis ajoute-les avec ajouter_recettes sans les renvoyer : le serveur garde les recettes vérifiées en brouillon.",
  "Pour changer une semaine déjà préparée, voir_semaine donne l'état, choisir_recettes et ecarter_recettes changent les recettes choisies, planifier_semaine valide ou refait le menu.",
  "Un ingrédient doit porter un nom du catalogue : cherche-le avec chercher_ingredient en cas de doute.",
  "Quand quelqu'un du foyer est allergique, dis-lui que le contrôle aide mais ne voit pas tout : il faut toujours lire la recette et l'étiquette des produits. Ne promets jamais qu'un plat est sans allergène.",
  "Un voyage est un séjour, un foyer à dates : voir_sejours les liste, prevoir_sejour en crée un, et foyer choisit celui dont on parle. Sans foyer, tu travailles sur celui où tu es connecté : si l'utilisateur parle de ses vacances, vérifie d'abord.",
  LANGUE_UTILISATEUR,
  "Étiquette chaque recette avec les envies auxquelles elle répond (champ envies) : le foyer s'en sert pour choisir.",
].join("\n")

const RecetteEtiquetee = Recette.extend({
  envies: z.array(Envie).max(6).optional().describe(`les envies auxquelles la recette répond vraiment (jamais plus de 3 en pratique), parmi : ${consignesEnvies.join(" ; ")}`),
})
const Recettes = z.array(RecetteEtiquetee).min(1).max(7)
const Noms = z.array(z.string().min(1).max(200)).min(1).max(7)
type Etiquetee = z.infer<typeof RecetteEtiquetee>
const nue = ({ envies: _, ...recette }: Etiquetee): Recette => recette

const texte = (t: string) => ({ content: [{ type: "text" as const, text: t }] })
const refus = (erreurs: string[]) => ({ content: [{ type: "text" as const, text: erreurs.join("\n") }], isError: true })

const liste = (titre: string, xs: string[]) => (xs.length ? [titre, ...xs.map((x) => `- ${x}`)] : [])
const compteRendu = (langue: Langue, semaine: string, noms: string[], ecartees: number, choisies: number, problemes: string[], rappel: string[]) =>
  [
    msg.ajoutees(semaine, noms)[langue],
    ...(ecartees ? [msg.ecartees(ecartees)[langue]] : []),
    ...(choisies ? [msg.choisies(choisies)[langue]] : []),
    ...liste(msg.signale()[langue], problemes),
    msg.retrouver()[langue],
    ...rappel,
  ].join("\n")

// Ce que les outils font dans un foyer, au nom de la fiche que l'utilisateur y a
function atelier(s: Semaines, m: Membre, langue: Langue) {
  const { now, foyerOf } = s
  const { brief, examiner, enregistrer } = redactionServices(s)
  const aPreparer = async () => {
    const { reglages, sejour } = await foyerOf(m)
    return semaineAPreparer(now(), (reglages.jour_session % 7) + 1, sejour)
  }
  // sans semaine, celle que cible l'application, validée ou non
  const semaineApp = async (semaine?: string) => semaine ?? aPreparer()
  const aRediger = async (semaine: string) => {
    const [valide] = await s.db.query("select 1 from semaines where foyer_id = $1 and semaine = $2 and menu is not null", [m.foyer_id, semaine])
    return !valide && !(await s.contexte(m, semaine)).personne
  }
  // pour rédiger : la première, à partir de celle-là, dont le menu n'est pas encore validé et où quelqu'un mange
  const semaineDe = async (semaine?: string) => {
    if (semaine) return semaine
    let cible = await aPreparer()
    for (let i = 0; i < 8 && !(await aRediger(cible)); i++) cible = decalerSemaine(cible, 1)
    return cible
  }
  // le même contrôle pour vérifier et pour ajouter : les recettes passent un plan à blanc de la semaine
  const controler = async (semaine: string | undefined, recettes: Recette[]) => {
    const b = await brief(m, await semaineDe(semaine), { nombre: recettes.length, consigne: "" })
    return { b, ...(await examiner(m, b.ctx, b.week.semaine, { recettes }, recettes.length, langue)) }
  }

  // le brouillon de la semaine avec ces recettes : refusé vide ou au-delà de 7
  const brouillonAvec = async (semaine: string, recettes: Etiquetee[] = [], retirer: string[] = []) => {
    const brouillon = fusionner(await lireBrouillon<Etiquetee>(s.db, m.id, semaine), recettes, retirer)
    if (!brouillon.length) throw new HttpError(422, [msg.brouillonVide()])
    if (brouillon.length > 7) throw new HttpError(422, [msg.brouillonPlein(brouillon.map((x) => x.nom))])
    return brouillon
  }

  const etiqueterCreees = async (creees: { id: string; nom: string }[], etiquettes: Map<string, string[]>) => {
    for (const c of creees.filter((x) => etiquettes.get(norm(x.nom))?.length)) await etiqueter(s.db, c.id, etiquettes.get(norm(c.nom)) ?? [])
  }
  return { m, semaineApp, semaineDe, brief, enregistrer, controler, brouillonAvec, etiqueterCreees }
}

// Le foyer rédige ses recettes avec son propre assistant : le serveur MCP lui donne le brief et les contrôles, au nom du membre authentifié
function serveurMcp(s: Semaines, sejours: Sejours, connecte: Membre, langue: Langue) {
  const { data } = s
  const serveur = new McpServer({ name: "batch-cooking", version: "1.0.0" }, { instructions: INSTRUCTIONS })
  const pour = async (foyer?: string) => atelier(s, await foyerVise(s, sejours, connecte, foyer), langue)
  const sauf = async (f: () => Promise<CallToolResult>): Promise<CallToolResult> => {
    try {
      return await f()
    } catch (e) {
      if (e instanceof HttpError) return refus(rendre(e.erreurs, langue))
      console.error(e)
      return refus([http.erreurInterneReessayer()[langue]])
    }
  }

  serveur.registerTool(
    "brief_semaine",
    {
      title: "Brief de la semaine",
      description: "Les consignes de rédaction et tout ce qu'il faut savoir du foyer pour une semaine : membres, régimes, allergies, équipement, budget, saison, recettes récentes et notées, catalogue d'ingrédients.",
      inputSchema: { foyer: Foyer, semaine: Semaine, nombre: z.number().int().min(1).max(7).optional().describe("nombre de recettes à rédiger"), consigne: long.optional().describe("demande du foyer pour cette semaine") },
      annotations: { idempotentHint: true },
    },
    ({ foyer, semaine, nombre, consigne }) => sauf(async () => {
      const { m, semaineDe, brief } = await pour(foyer)
      const b = await brief(m, await semaineDe(semaine), { nombre, consigne: consigne ?? "" })
      // un nouveau brief commence une rédaction : le brouillon d'une conversation abandonnée ne s'y mêle pas
      await ecrireBrouillon(s.db, m.id, b.week.semaine, [])
      return texte([`Semaine ${b.week.semaine} : rédige ${b.nombre} recettes.`, "", LANGUE_UTILISATEUR, "", "# Consignes de rédaction", SYSTEM, "", "# Le foyer", b.texte].join("\n"))
    }),
  )

  serveur.registerTool(
    "chercher_ingredient",
    {
      title: "Chercher un ingrédient",
      description: "Les articles du catalogue dont le nom ou un alias contient le terme, avec leur unité de vente et leur prix.",
      inputSchema: { terme: z.string().trim().min(2).max(100) },
      annotations: { readOnlyHint: true },
    },
    async ({ terme }) => {
      const trouves = Object.entries(data.catalog)
        .filter(([nom, it]) => [nom, ...(it.alias ?? [])].some((n) => has(n, terme)))
        .slice(0, 30)
        .map(([nom, it]) => `- ${nom} (${it.unite}, ${it.prix} €${it.unite === "piece" ? " la pièce" : " le kg ou le litre"})`)
      return texte(trouves.length ? trouves.join("\n") : msg.aucunArticle(terme)[langue])
    },
  )

  const nonVide = (brouillon: Etiquetee[]) => {
    if (!brouillon.length) throw new HttpError(422, [msg.brouillonVide()])
    return brouillon
  }

  // les recettes à ajouter : celles envoyées telles quelles, sinon celles nommées du brouillon, sinon tout le brouillon
  const choisir = (brouillon: Etiquetee[], noms?: string[], recettes?: Etiquetee[]) => {
    if (recettes) return fusionner([], recettes)
    const absents = nomsAbsents(brouillon, noms ?? [])
    if (absents.length) throw new HttpError(422, [msg.absentsDuBrouillon(absents)])
    return nonVide(parNoms(brouillon, noms))
  }

  serveur.registerTool(
    "verifier_recettes",
    {
      title: "Vérifier des recettes",
      description:
        "Contrôle les recettes du brouillon de la semaine sans rien ajouter à la semaine : ingrédients hors catalogue, unités impossibles, allergies, régimes, budget, durée, repas non couverts. Les recettes passées rejoignent le brouillon (même nom : elles remplacent l'ancienne version) et tout le brouillon est contrôlé ensemble. Corrige tout ce qui est signalé en ne renvoyant que les recettes corrigées.",
      inputSchema: {
        foyer: Foyer,
        semaine: Semaine,
        recettes: Recettes.optional().describe("les recettes nouvelles ou corrigées seulement ; celles du brouillon qui ne changent pas y restent"),
        retirer: Noms.optional().describe("noms des recettes à retirer du brouillon"),
      },
      annotations: { idempotentHint: true },
    },
    ({ foyer, semaine, recettes, retirer }) => sauf(async () => {
      const { m, semaineDe, controler, brouillonAvec } = await pour(foyer)
      const sem = await semaineDe(semaine)
      const brouillon = await brouillonAvec(sem, recettes, retirer)
      const r = await controler(sem, brouillon.map(nue))
      await ecrireBrouillon(s.db, m.id, sem, brouillon)
      const verdict = liste(msg.aCorriger()[langue], r.problemes).join("\n") || msg.passentLeControle(r.recettes.length)[langue]
      return texte([verdict, msg.brouillon(brouillon.map((x) => x.nom))[langue], ...rappelAllergies(r.b.ctx.convives, langue)].join("\n"))
    }),
  )

  serveur.registerTool(
    "ajouter_recettes",
    {
      title: "Ajouter des recettes",
      description:
        "Enregistre en idées de la semaine les recettes du brouillon (toutes, ou celles nommées) ou celles passées, que le foyer choisit ensuite dans l'application ; les recettes ajoutées quittent le brouillon. Une recette invalide ou qu'un allergique ne peut pas manger est écartée ; prise du brouillon, elle y reste pour être corrigée.",
      inputSchema: {
        foyer: Foyer,
        semaine: Semaine,
        noms: Noms.optional().describe("n'ajouter que ces recettes du brouillon"),
        recettes: Recettes.optional().describe("inutile après verifier_recettes : des recettes à ajouter telles quelles, sans passer par le brouillon"),
      },
    },
    ({ foyer, semaine, noms, recettes }) => sauf(async () => {
      const { m, semaineDe, controler, enregistrer, etiqueterCreees } = await pour(foyer)
      const sem = await semaineDe(semaine)
      const brouillon = await lireBrouillon<Etiquetee>(s.db, m.id, sem)
      const choix = choisir(brouillon, noms, recettes)
      const etiquettes = new Map(choix.map((x) => [norm(x.nom), x.envies ?? []]))
      const r = await controler(sem, choix.map(nue))
      if (r.recettes.length === 0) return refus([msg.aucuneAjoutee()[langue], ...r.problemes])
      const deja = new Set(r.b.week.propositions.map((p) => norm(p.recette.nom)))
      const nouvelles = r.recettes.filter((x) => !deja.has(norm(x.nom)))
      const ignorees = r.recettes.filter((x) => deja.has(norm(x.nom))).map((x) => msg.dejaLa(x.nom)[langue])
      const creees = nouvelles.length ? await enregistrer(m, r.b.ctx, r.b.week, nouvelles, r.b.recentes) : []
      await etiqueterCreees(creees, etiquettes)
      // une fois dans la semaine, les recettes valides quittent le brouillon ; les écartées y restent pour être corrigées
      await ecrireBrouillon(s.db, m.id, sem, fusionner(brouillon, [], r.recettes.map((x) => x.nom)))
      if (nouvelles.length === 0) return texte(msg.dejaDansLaSemaine(r.b.week.semaine)[langue])
      const choisies = (await s.weekView(m, r.b.week.semaine)).propositions.filter((p) => p.portions > 0).length
      return texte(compteRendu(langue, r.b.week.semaine, creees.map((c) => c.nom), r.ecartees, choisies, [...ignorees, ...r.problemes], rappelAllergies(r.b.ctx.convives, langue)))
    }),
  )

  outilsSemaine(serveur, { s, pour, langue, sauf })
  outilsSejours(serveur, { s, sejours, m: connecte, langue, sauf })

  serveur.registerPrompt(
    "rediger_semaine",
    { title: "Rédiger la semaine", description: "Rédige les recettes de la semaine du foyer", argsSchema: { consigne: long.optional() } },
    ({ consigne }) => ({
      messages: [{ role: "user", content: { type: "text", text: `Rédige les recettes de batch cooking de ma semaine.${consigne ? ` ${consigne}` : ""} ${INSTRUCTIONS}` } }],
    }),
  )
  return serveur
}

// Sans état : un serveur par requête, réponses JSON (pas de flux SSE à tenir ouvert derrière Traefik)
export function routesMcp(app: Hono<Env>, s: Semaines, sejours: Sejours) {
  // sans session, rien à écouter en GET ni à fermer en DELETE : sinon le flux SSE resterait ouvert
  app.on(["GET", "DELETE"], "/mcp", (c) => c.json({ erreurs: [http.methodeNonPrise()[c.get("langue")]] }, 405))
  app.post("/mcp", async (c) => {
    const jeton = c.req.header("authorization")?.replace(/^Bearer /, "")
    const membre = jeton && ((await membreAssistant(s.db, jeton)) ?? (await membreDuTelephone(s.db, jeton)))
    // l'en-tête indique à l'assistant où commence la connexion OAuth
    if (!membre) return c.json({ erreurs: [http.jetonInvalide()[c.get("langue")]] }, 401, { "www-authenticate": `Bearer resource_metadata="${metadonneesRessource(c)}"` })
    const transport = new WebStandardStreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true })
    await serveurMcp(s, sejours, membre, c.get("langue")).connect(transport)
    return transport.handleRequest(c.req.raw)
  })
}

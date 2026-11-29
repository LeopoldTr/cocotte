import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { mcp as msg } from "../bc/messages/mcp.ts"
import { rendre } from "../bc/messages.ts"
import type { Langue } from "../bc/messages.ts"
import { z } from "zod"
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js"
import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js"
import { decalerSemaine, semaineCible } from "../bc/calendrier.ts"
import { has, norm } from "../bc/commun.ts"
import { consignesEnvies, Envie, etiqueter } from "./envies.ts"
import { SYSTEM } from "./consignes.ts"
import { HttpError, membreDuTelephone } from "./http.ts"
import { membreAssistant, metadonneesRessource } from "./oauth.ts"
import type { Env, Membre } from "./http.ts"
import { recetteServices } from "./recettes.ts"
import { redactionServices } from "./redaction.ts"
import { long, Recette, WEEK } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

// les consignes restent en français ; l'assistant parle à l'utilisateur dans la langue de celui-ci, les recettes restent en français
const LANGUE_UTILISATEUR = "Parle à l'utilisateur dans sa langue (celle de ses messages), même si ces consignes sont en français ; les recettes, elles, restent rédigées en français avec les noms du catalogue."

const INSTRUCTIONS = [
  "Batch cooking d'un foyer : tu rédiges les recettes de sa semaine, l'application les contrôle, les planifie et fait les courses.",
  "Commence par brief_semaine, rédige les recettes en suivant ses consignes, passe-les à verifier_recettes et corrige tout ce qu'il signale, puis ajoute-les avec ajouter_recettes.",
  "Un ingrédient doit porter un nom du catalogue : cherche-le avec chercher_ingredient en cas de doute.",
  LANGUE_UTILISATEUR,
  "Étiquette chaque recette avec les envies auxquelles elle répond (champ envies) : le foyer s'en sert pour choisir.",
].join("\n")

const Semaine = z.string().regex(WEEK, "format AAAA-Wss attendu").optional().describe("semaine ISO AAAA-Wss, par défaut celle que prépare l'application")
const RecetteEtiquetee = Recette.extend({
  envies: z.array(Envie).max(6).optional().describe(`les envies auxquelles la recette répond vraiment (jamais plus de 3 en pratique), parmi : ${consignesEnvies.join(" ; ")}`),
})
const Recettes = z.array(RecetteEtiquetee).min(1).max(7)
type Etiquetee = z.infer<typeof RecetteEtiquetee>
const nue = ({ envies: _, ...recette }: Etiquetee): Recette => recette

const texte = (t: string) => ({ content: [{ type: "text" as const, text: t }] })
const refus = (erreurs: string[]) => ({ content: [{ type: "text" as const, text: erreurs.join("\n") }], isError: true })

const unique = (xs: Recette[]) => xs.filter((x, i) => xs.findIndex((y) => norm(y.nom) === norm(x.nom)) === i)
const liste = (titre: string, xs: string[]) => (xs.length ? [titre, ...xs.map((x) => `- ${x}`)] : [])
const compteRendu = (langue: Langue, semaine: string, noms: string[], ecartees: number, choisies: number, problemes: string[]) =>
  [
    msg.ajoutees(semaine, noms)[langue],
    ...(ecartees ? [msg.ecartees(ecartees)[langue]] : []),
    ...(choisies ? [msg.choisies(choisies)[langue]] : []),
    ...liste(msg.signale()[langue], problemes),
    msg.retrouver()[langue],
  ].join("\n")

// Le foyer rédige ses recettes avec son propre assistant : le serveur MCP lui donne le brief et les contrôles, au nom du membre authentifié
function serveurMcp(s: Semaines, m: Membre, langue: Langue) {
  const { data, now, weekView, foyerOf } = s
  const { brief, examiner, enregistrer } = redactionServices({ ...s, autonome: recetteServices(s).autonome })
  const serveur = new McpServer({ name: "batch-cooking", version: "1.0.0" }, { instructions: INSTRUCTIONS })
  // sans semaine : la première, à partir de celle que prépare l'application, dont le menu n'est pas encore validé
  const semaineDe = async (semaine?: string) => {
    if (semaine) return semaine
    let cible = semaineCible(now(), ((await foyerOf(m)).reglages.jour_session % 7) + 1)
    for (let i = 0; i < 8; i++, cible = decalerSemaine(cible, 1)) {
      if (!(await s.db.query("select 1 from semaines where foyer_id = $1 and semaine = $2 and menu is not null", [m.foyer_id, cible])).length) break
    }
    return cible
  }
  const sauf = async (f: () => Promise<ReturnType<typeof texte>>) => {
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
      inputSchema: { semaine: Semaine, nombre: z.number().int().min(1).max(7).optional().describe("nombre de recettes à rédiger"), consigne: long.optional().describe("demande du foyer pour cette semaine") },
      annotations: { idempotentHint: true },
    },
    ({ semaine, nombre, consigne }) => sauf(async () => {
      const b = await brief(m, await semaineDe(semaine), { nombre, consigne: consigne ?? "" })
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

  // le même contrôle pour vérifier et pour ajouter : les recettes passent un plan à blanc de la semaine
  const controler = async (semaine: string | undefined, recettes: Recette[]) => {
    const b = await brief(m, await semaineDe(semaine), { nombre: recettes.length, consigne: "" })
    return { b, ...(await examiner(m, b.ctx, b.week.semaine, { recettes }, recettes.length, langue)) }
  }

  serveur.registerTool(
    "verifier_recettes",
    {
      title: "Vérifier des recettes",
      description: "Contrôle des recettes rédigées sans rien enregistrer : ingrédients hors catalogue, unités impossibles, allergies, régimes, budget, durée, repas non couverts. Corrige tout ce qui est signalé avant ajouter_recettes.",
      inputSchema: { semaine: Semaine, recettes: Recettes },
      annotations: { idempotentHint: true },
    },
    ({ semaine, recettes }) => sauf(async () => {
      const r = await controler(semaine, recettes.map(nue))
      return texte(liste(msg.aCorriger()[langue], r.problemes).join("\n") || msg.passentLeControle(r.recettes.length)[langue])
    }),
  )

  const etiqueterCreees = async (creees: { id: string; nom: string }[], etiquettes: Map<string, string[]>) => {
    for (const c of creees.filter((x) => etiquettes.get(norm(x.nom))?.length)) await etiqueter(s.db, c.id, etiquettes.get(norm(c.nom)) ?? [])
  }

  serveur.registerTool(
    "ajouter_recettes",
    {
      title: "Ajouter des recettes",
      description: "Enregistre les recettes en idées de la semaine, que le foyer choisit ensuite dans l'application. Une recette invalide ou qu'un allergique ne peut pas manger est écartée.",
      inputSchema: { semaine: Semaine, recettes: Recettes },
    },
    ({ semaine, recettes }) => sauf(async () => {
      // un assistant qui réessaie ou renvoie toute la liste n'ajoute pas de doublon, et le contrôle ne les compte pas
      const etiquettes = new Map(recettes.map((x) => [norm(x.nom), x.envies ?? []]))
      const r = await controler(semaine, unique(recettes.map(nue)))
      if (r.recettes.length === 0) return refus([msg.aucuneAjoutee()[langue], ...r.problemes])
      const deja = new Set(r.b.week.propositions.map((p) => norm(p.recette.nom)))
      const nouvelles = r.recettes.filter((x) => !deja.has(norm(x.nom)))
      if (nouvelles.length === 0) return texte(msg.dejaDansLaSemaine(r.b.week.semaine)[langue])
      const ignorees = r.recettes.filter((x) => deja.has(norm(x.nom))).map((x) => msg.dejaLa(x.nom)[langue])
      const creees = await enregistrer(m, r.b.ctx, r.b.week, nouvelles, r.b.recentes)
      await etiqueterCreees(creees, etiquettes)
      const choisies = (await weekView(m, r.b.week.semaine)).propositions.filter((p) => p.portions > 0).length
      return texte(compteRendu(langue, r.b.week.semaine, creees.map((c) => c.nom), r.ecartees, choisies, [...ignorees, ...r.problemes]))
    }),
  )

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
export function routesMcp(app: Hono<Env>, s: Semaines) {
  // sans session, rien à écouter en GET ni à fermer en DELETE : sinon le flux SSE resterait ouvert
  app.on(["GET", "DELETE"], "/mcp", (c) => c.json({ erreurs: [http.methodeNonPrise()[c.get("langue")]] }, 405))
  app.post("/mcp", async (c) => {
    const jeton = c.req.header("authorization")?.replace(/^Bearer /, "")
    const membre = jeton && ((await membreAssistant(s.db, jeton)) ?? (await membreDuTelephone(s.db, jeton)))
    // l'en-tête indique à l'assistant où commence la connexion OAuth
    if (!membre) return c.json({ erreurs: [http.jetonInvalide()[c.get("langue")]] }, 401, { "www-authenticate": `Bearer resource_metadata="${metadonneesRessource(c)}"` })
    const transport = new WebStandardStreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true })
    await serveurMcp(s, membre, c.get("langue")).connect(transport)
    return transport.handleRequest(c.req.raw)
  })
}

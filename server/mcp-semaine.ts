import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js"
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js"
import { z } from "zod"
import { mcp as msg } from "../bc/messages/mcp.ts"
import type { Langue } from "../bc/messages.ts"
import { norm } from "../bc/commun.ts"
import { HttpError } from "./http.ts"
import type { Membre } from "./http.ts"
import { valider } from "./plan.ts"
import { long, WEEK } from "./schemas.ts"
import type { Semaines } from "./semaines.ts"

export const Semaine = z.string().regex(WEEK, "format AAAA-Wss attendu").optional().describe("semaine ISO AAAA-Wss, par défaut celle que prépare l'application")

type Reponse = Awaited<ReturnType<Semaines["weekResponse"]>>
type Contexte = { s: Semaines; m: Membre; langue: Langue; semaineDe: (semaine?: string) => Promise<string>; sauf: (f: () => Promise<CallToolResult>) => Promise<CallToolResult> }

const texte = (...parties: string[]): CallToolResult => ({ content: [{ type: "text", text: parties.join("\n") }] })
const lignes = (titre: string, xs: string[]) => (xs.length ? [titre, ...xs.map((x) => `- ${x}`)] : [])

// la semaine telle que l'application l'affiche : idées et portions, objectif, aperçu du coût et des repas couverts, erreurs bloquantes
function resume(r: Reponse, langue: Langue) {
  const a = r.apercu
  return [
    msg.semaineVue(r.semaine, r.menu !== null, r.objectif, r.portions)[langue],
    ...(r.propositions.length ? lignes(msg.idees()[langue], r.propositions.map((p) => `${p.recette.nom} : ${msg.portions(p.portions)[langue]}`)) : [msg.aucuneIdee()[langue]]),
    a ? msg.apercu(a.cout, r.budget, a.couverts.servis, a.couverts.total)[langue] : msg.aucunApercu()[langue],
    ...lignes(msg.bloquantes()[langue], a?.erreurs.map((e) => e.texte) ?? []),
  ].join("\n")
}

// les outils qui changent le choix et le plan d'une semaine, appelant les mêmes services que les routes de l'application
export function outilsSemaine(serveur: McpServer, { s, m, langue, semaineDe, sauf }: Contexte) {
  const { weekView, weekResponse, ensureWeek, fixerPortions, ecarterIdee } = s
  const reponse = async (semaine: string) => weekResponse(m, await weekView(m, semaine), langue)

  // les idées de la semaine retrouvées par leur nom, tout ou rien : un nom inconnu liste les idées disponibles
  const parNoms = (week: Awaited<ReturnType<typeof weekView>>, noms: string[]) => {
    const connues = new Map(week.propositions.map((p) => [norm(p.recette.nom), p]))
    const inconnus = noms.filter((n) => !connues.has(norm(n)))
    if (inconnus.length) throw new HttpError(422, [msg.nomInconnu(inconnus, week.propositions.map((p) => p.recette.nom))])
    return noms.flatMap((n) => connues.get(norm(n)) ?? [])
  }

  serveur.registerTool(
    "voir_semaine",
    {
      title: "Voir la semaine",
      description: "L'état d'une semaine comme l'application l'affiche : idées et portions choisies, objectif de portions, menu validé ou non, aperçu (coût face au budget, repas couverts, erreurs bloquantes).",
      inputSchema: { semaine: Semaine },
      annotations: { readOnlyHint: true },
    },
    ({ semaine }) => sauf(async () => texte(resume(await weekResponse(m, await ensureWeek(m, await semaineDe(semaine)), langue), langue))),
  )

  serveur.registerTool(
    "choisir_recettes",
    {
      title: "Choisir des recettes",
      description:
        "Fixe les portions d'idées de la semaine, désignées par leur nom : 0 retire la recette de la sélection sans la retirer des idées. Marche aussi sur une semaine dont le menu est validé (le plan reste à refaire avec planifier_semaine). Renvoie l'aperçu à jour.",
      inputSchema: { semaine: Semaine, choix: z.array(z.object({ nom: z.string().min(1).max(200), portions: z.number().int().min(0).max(40) })).min(1).max(20) },
      annotations: { idempotentHint: true },
    },
    ({ semaine, choix }) => sauf(async () => {
      const week = await ensureWeek(m, await semaineDe(semaine))
      const idees = parNoms(week, choix.map((c) => c.nom))
      for (const [i, p] of idees.entries()) await fixerPortions(m, week.id, p.recette.id, choix[i].portions)
      return texte(msg.choisiesMaj(choix.length)[langue], resume(await reponse(week.semaine), langue))
    }),
  )

  serveur.registerTool(
    "ecarter_recettes",
    {
      title: "Écarter des recettes",
      description: "Retire des idées de la semaine, désignées par leur nom ; la raison nourrit le brief des prochaines semaines. Les recettes restent dans la bibliothèque.",
      inputSchema: { semaine: Semaine, noms: z.array(z.string().min(1).max(200)).min(1).max(20), raison: long.optional().describe("pourquoi le foyer n'en veut pas") },
    },
    ({ semaine, noms, raison }) => sauf(async () => {
      const week = await weekView(m, await semaineDe(semaine))
      const idees = parNoms(week, noms)
      for (const p of idees) await ecarterIdee(week.id, { id: p.recette.id, nom: p.recette.nom }, raison ?? "")
      return texte(msg.ecarteesMaj(idees.map((p) => p.recette.nom))[langue], resume(await reponse(week.semaine), langue))
    }),
  )

  serveur.registerTool(
    "planifier_semaine",
    {
      title: "Planifier la semaine",
      description:
        "Valide le menu de la semaine à partir des recettes choisies, ou le refait si la semaine est déjà validée : le menu est remplacé et le déroulé de cuisine repart de zéro, étapes cochées comprises. Si la sélection n'a pas changé, rien n'est touché. Refusé si aucune recette n'est choisie.",
      inputSchema: { semaine: Semaine },
    },
    ({ semaine }) => sauf(async () => {
      const week = await ensureWeek(m, await semaineDe(semaine))
      const { inchange, ...r } = await valider(s, m, week, langue)
      return texte((inchange ? msg.planInchange() : msg.planFait(week.menu !== null))[langue], resume(r, langue))
    }),
  )
}

// Le foyer des flows Maestro (creer-foyer.yaml) : Camille, Sam et Lina, enfant allergique aux arachides ; puis une semaine choisie et validée.
import type { Probleme } from "../../bc/problemes.ts"
import { IDEES } from "./recettes-factices.ts"

// les champs lus ici ; le reste de la réponse passe tel quel
type Semaine = {
  session_statut: string | null
  session_erreurs: string[]
  propositions: { portions: number }[]
  apercu?: { erreurs: Probleme[] }
  menu: { plats: unknown[]; session: { titre: string }[] }
}
type Reponse = Partial<Semaine> & { jeton?: string; foyer?: { code: string }; result?: { isError?: boolean; content: { text: string }[] } }
type Appel = (method: string, path: string, body?: unknown, jeton?: string) => Promise<{ status: number; body: Reponse }>

const attendre = async (appel: Appel, semaine: string, jeton: string) => {
  for (let i = 0; i < 600; i++) {
    const week = (await appel("GET", `/semaines/${semaine}`, undefined, jeton)).body as Semaine
    if (week.session_statut !== "en_cours") return week
    await new Promise((resolve) => setTimeout(resolve, 50))
  }
  throw new Error(`session_statut toujours en_cours sur ${semaine}`)
}

// un outil du MCP (l'appel envoie accept json et event-stream), appelé comme un assistant avec le jeton du téléphone ; la réponse JSON-RPC revient en JSON (serveur sans état)
const outil = async (appel: Appel, jeton: string, name: string, args: object) => {
  const r = await appel("POST", "/mcp", { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name, arguments: args } }, jeton)
  const { isError, content } = r.body.result ?? { isError: true, content: [{ text: JSON.stringify(r.body) }] }
  if (isError) throw new Error(`${name} : ${content.map((c) => c.text).join(" ")}`)
  return content.map((c) => c.text).join("\n")
}

const verifier = (r: { status: number; body: Reponse }, quoi: string) => {
  if (r.status >= 300) throw new Error(`${quoi} : ${r.status} ${JSON.stringify(r.body)}`)
  return r.body
}

// session le samedi : le plan commence le dimanche ; comme creer-foyer.yaml, dimanche off, courses le samedi au marché, four et airfryer
export const JOUR_SESSION = 6

export async function foyerType(appel: Appel, prenom = "Camille") {
  const f = verifier(await appel("POST", "/foyers", { membre: prenom }), "création du foyer")
  verifier(await appel("POST", "/membres", { nom: "Sam" }, f.jeton), "ajout de Sam")
  verifier(await appel("POST", "/membres", { nom: "Lina", profil: { part: 0.5, allergenes: ["arachides"] } }, f.jeton), "ajout de Lina")
  verifier(await appel("PUT", "/foyer/reglages", { jour_session: JOUR_SESSION, jours_off: [7], jour_courses: 6, lieu_courses: "marche", equipement: ["four", "airfryer"], pret: true }, f.jeton), "réglages")
  return { jeton: f.jeton as string, code: f.foyer?.code as string }
}

// les idées de l'assistant (présélectionnées au premier ajout), au nombre que demande le brief
async function ajouterIdees(appel: Appel, semaine: string, jeton: string) {
  const brief = await outil(appel, jeton, "brief_semaine", { semaine })
  const nombre = Number(/rédige (\d+) recettes/.exec(brief)?.[1])
  await outil(appel, jeton, "ajouter_recettes", { semaine, recettes: IDEES.slice(0, nombre) })
}

// les idées, puis le plan et son déroulé
export async function semaineValidee(appel: Appel, semaine: string, jeton: string) {
  await ajouterIdees(appel, semaine, jeton)
  verifier(await appel("POST", `/semaines/${semaine}/plan`, {}, jeton), "plan")
  const week = await attendre(appel, semaine, jeton)
  if (week.session_statut !== "prete") throw new Error(`déroulé : ${JSON.stringify(week.session_erreurs)}`)
  return week
}

const JOURS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const jourAParis = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Paris", weekday: "short" })

// le jour d'hier à Paris (1 lundi … 7 dimanche) : le dernier de ces jours avant la session de la semaine cible est déjà passé
export const jourDHier = (now: Date) => ((JOURS.indexOf(jourAParis.format(now)) + 6) % 7) + 1

import type { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js"
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js"
import { z } from "zod"
import { norm } from "../bc/commun.ts"
import { mcpSejours as msg } from "../bc/messages/mcp-sejours.ts"
import { rendre } from "../bc/messages.ts"
import type { Langue } from "../bc/messages.ts"
import type { Dates } from "../bc/sejours.ts"
import { HttpError } from "./http.ts"
import type { Membre } from "./http.ts"
import { DatesSejour, NouveauSejour } from "./sejours.ts"
import type { Sejours } from "./sejours.ts"
import type { Semaines } from "./semaines.ts"

// Le foyer visé par un outil : celui où l'assistant est connecté, ou un autre de la même personne, avec les mêmes droits que son téléphone
export const Foyer = z.string().min(1).max(200).optional().describe("nom ou identifiant d'un séjour ou d'une maison de l'utilisateur, tel que voir_sejours l'affiche ; absent, le foyer où tu es connecté")

export const foyerVise = async (s: Semaines, sejours: Sejours, m: Membre, foyer?: string): Promise<Membre> => {
  if (!foyer) return m
  const es = await sejours.espaces(m)
  const q = foyer.trim().toLowerCase()
  const parId = es.filter((e) => e.id === q || q.endsWith(`[${e.id.slice(0, 8)}]`) || e.id.slice(0, 8) === q)
  const vus = parId.length ? parId : es.filter((e) => norm(e.nom) === norm(foyer))
  if (vus.length !== 1) throw new HttpError(422, [msg.foyerInconnu(foyer, es.map(etiquette))])
  const [membre] = await s.db.query<Membre>("select id, foyer_id, nom, preferences, profil from membres where id = $1", [vus[0].membre])
  return membre
}

type Espace = Awaited<ReturnType<Sejours["espaces"]>>[number]
const etiquette = (e: { id: string; nom: string }) => `${e.nom} [${e.id.slice(0, 8)}]`
const texte = (lignes: string[]): CallToolResult => ({ content: [{ type: "text", text: lignes.join("\n") }] })

type Contexte = { s: Semaines; sejours: Sejours; m: Membre; langue: Langue; sauf: (f: () => Promise<CallToolResult>) => Promise<CallToolResult> }

export function outilsSejours(serveur: McpServer, { s, sejours, m, langue, sauf }: Contexte) {
  const ligne = (e: Espace, applique: string) => `- ${etiquette(e)} : ${(e.sejour ? msg.sejour(e.sejour) : msg.maison())[langue]} ; ${e.personnes.join(", ")}${e.id === applique ? ` (${msg.ici()[langue]})` : ""}`

  serveur.registerTool(
    "voir_sejours",
    {
      title: "Voir la maison et les séjours",
      description: "Les foyers de l'utilisateur : ses maisons et ses séjours (vacances, week-end), leurs dates, leurs personnes, et celui de son prochain repas. Passe ensuite le nom ou l'identifiant dans foyer pour travailler sur la semaine d'un séjour.",
      inputSchema: {},
      annotations: { readOnlyHint: true },
    },
    () => sauf(async () => {
      const es = await sejours.espaces(m)
      const applique = sejours.applique(es, m.foyer_id)
      return texte(es.map((e) => ligne(e, applique)))
    }),
  )

  const chevauche = (xs: Awaited<ReturnType<Sejours["creer"]>>["chevauche"]) => xs.map((x) => msg.chevauche(x.qui, x.nom, x)[langue])

  serveur.registerTool(
    "prevoir_sejour",
    {
      title: "Prévoir un séjour",
      description:
        "Crée un séjour depuis la maison : le lieu, le premier et le dernier repas pris sur place, et qui vient. Les personnes de la maison viennent toutes par défaut, avec leurs régimes et leurs allergies ; pour chaque invité, demande ses allergies avant de créer. La maison ne prévoit plus de repas pour les absents ; une semaine déjà validée ne change pas toute seule.",
      inputSchema: {
        lieu: NouveauSejour.shape.nom,
        debut: DatesSejour.shape.debut.describe("premier repas sur place"),
        fin: DatesSejour.shape.fin.describe("dernier repas sur place"),
        personnes: z.array(z.string().min(1).max(200)).max(50).optional().describe("prénoms des personnes de la maison qui partent, toutes par défaut ; l'utilisateur part toujours"),
        invites: NouveauSejour.shape.invites.optional().describe("ceux qui ne sont pas de la maison : nom, et profil avec leurs allergenes"),
      },
    },
    ({ lieu, debut, fin, personnes, invites }) => sauf(async () => {
      const ici = await s.fiches(m)
      const designer = (nom: string) => {
        const vus = ici.filter((x) => norm(x.nom) === norm(nom))
        if (vus.length !== 1) throw new HttpError(422, [msg.personneInconnue(nom, ici.map((x) => x.nom))])
        return vus[0].id
      }
      const r = await sejours.creer(m, { nom: lieu, debut, fin, membres: personnes?.map(designer), invites: invites ?? [] })
      const cree = (await sejours.espaces(m)).find((e) => e.id === r.foyer.id)
      return texte([msg.prevu()[langue], ...(cree ? [ligne(cree, "")] : []), ...chevauche(r.chevauche)])
    }),
  )

  const redater = async (la: Membre, { lieu, debut, fin }: { lieu?: string } & Partial<Dates>) => {
    const { sejour } = await s.foyerOf(la)
    if (!sejour) throw new HttpError(409, [msg.maisonSansDates()])
    return sejours.dater(la, { nom: lieu, debut: debut ?? sejour.debut, fin: fin ?? sejour.fin, personnes: [] }, langue)
  }

  serveur.registerTool(
    "modifier_sejour",
    {
      title: "Changer ou annuler un séjour",
      description: "Change les dates ou le lieu d'un séjour, ou l'annule (il reste lisible, et peut reprendre avec de nouvelles dates). Dit ce qui change dans les semaines déjà validées, sans y toucher : planifier_semaine les refait si l'utilisateur le veut.",
      inputSchema: { foyer: z.string().min(1).max(200).describe("nom ou identifiant du séjour"), lieu: NouveauSejour.shape.nom.optional(), debut: DatesSejour.shape.debut.optional(), fin: DatesSejour.shape.fin.optional(), annuler: z.boolean().optional() },
    },
    ({ foyer, annuler, ...voulu }) => sauf(async () => {
      const la = await foyerVise(s, sejours, m, foyer)
      const r = annuler ? await sejours.annuler(la, langue) : await redater(la, voulu)
      const changees = r.changements.flatMap((x) => [msg.semaineChangee(x.foyer.nom, x.semaine)[langue], ...x.textes.map((t) => `- ${t}`)])
      return texte([(annuler ? msg.annule() : msg.change())[langue], ...chevauche(r.chevauche), ...(changees.length ? changees : rendre([msg.rienDeValide()], langue))])
    }),
  )
}

// Sème par l'API de vérification le foyer des flows et sa semaine validée, puis affiche le code d'invitation pour app/maestro/rejoindre.yaml.
import { jourParis, semaineCible } from "../../bc/calendrier.ts"
import { DAY } from "../../bc/commun.ts"
import { lireEtat } from "./etat-env.ts"
import { foyerType, jourDHier, JOUR_SESSION, semaineValidee } from "./foyer-type.ts"

const etat = lireEtat()
const appel = async (method: string, path: string, body?: unknown, jeton?: string) => {
  const res = await fetch(`http://127.0.0.1:${etat.PORT}${path}`, {
    method,
    headers: { "content-type": "application/json", accept: "application/json, text/event-stream", ...(jeton && { authorization: `Bearer ${jeton}` }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  })
  return { status: res.status, body: await res.json() }
}
// la semaine qu'ouvre l'app pour ce foyer (targetWeek dans app/lib/core/weeks.dart), le plan commençant le lendemain de la session
const semaine = semaineCible(new Date(), (JOUR_SESSION % 7) + 1)
const { jeton, code } = await foyerType(appel)
const week = await semaineValidee(appel, semaine, jeton)
// les courses hier : le soir des courses est passé quel que soit le jour, la carte « Combien as-tu dépensé ? » attend app/maestro/depense.yaml
await appel("PUT", "/foyer/reglages", { jour_courses: jourDHier(new Date()) }, jeton)
// la semaine vient d'être validée : sans date écrite, ses courses seraient aujourd'hui au plus tôt
const hier = await appel("PUT", `/semaines/${semaine}/date-courses`, { date: jourParis(new Date(Date.now() - DAY)) }, jeton)
if (hier.status !== 200) throw new Error(`date des courses : ${hier.status} ${JSON.stringify(hier.body)}`)
console.log(`semaine ${semaine} validée : ${week.menu.plats.length} plats, ${week.menu.session.length} étapes`)
console.log(`CODE=${code}`)

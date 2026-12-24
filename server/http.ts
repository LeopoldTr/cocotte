import { createHash, randomBytes } from "node:crypto"
import { z } from "zod"
import { http } from "../bc/messages/http.ts"
import { t } from "../bc/messages.ts"
import type { Langue, Texte } from "../bc/messages.ts"
import type { Db } from "./db.ts"
import type { Preferences, Profil } from "./schemas.ts"

// decalage : les minutes à ajouter à UTC là où est son téléphone ; absent (assistant, ancienne app), l'heure de Paris
export type Membre = { id: string; foyer_id: string; nom: string; preferences: Preferences; profil: Profil; decalage?: number }
export type Env = { Variables: { membre: Membre; langue: Langue } }
// un minuteur de la session, vu par tout le foyer ; par : le prénom de celui qui l'a lancé ; plat et etape (1..n) : l'étape en cuisson
export type Minuteur = { id: string; nom: string; fin: string; par: string; plat?: string; etape?: number }

// le membre dont le téléphone porte ce jeton
export const membreDuTelephone = async (db: Db, jeton: string) =>
  (await db.query<Membre>("select id, foyer_id, nom, preferences, profil from membres where jeton_hash = $1", [hash(jeton)]))[0]

// L'heure du téléphone, envoyée à chaque requête : un séjour se compte à l'heure où l'on y mange
const Decalage = z.string().regex(/^-?\d{1,3}$/).transform(Number).pipe(z.number().min(-720).max(840)).optional().catch(undefined)
export const decalageDe = (entete: string | undefined) => Decalage.parse(entete)

export const union = (lists: string[][]) => [...new Set(lists.flat())]

export const newJeton = () => randomBytes(32).toString("base64url")
export const hash = (jeton: string) => createHash("sha256").update(jeton).digest("hex")

export class HttpError extends Error {
  status: 400 | 401 | 403 | 404 | 409 | 413 | 422 | 502 | 503
  erreurs: Texte[]
  // pourquoi, en une proposition que l'app pose dans sa propre phrase (« le budget de 60 € est trop bas… »)
  raison?: Texte
  constructor(status: HttpError["status"], erreurs: Texte[], raison?: Texte) {
    super(erreurs.map((e) => e.fr).join("; "))
    this.status = status
    this.erreurs = erreurs
    this.raison = raison
  }
}

// les messages écrits à la main dans les schémas (les autres viennent de la locale de zod)
export const MESSAGES_EN: Record<string, string> = { "caractère nul interdit": "null character not allowed", "en double": "duplicate", "https, ou http sur la machine locale": "https, or http on the local machine" }

// Les problèmes d'une validation zod échouée dans les deux langues, « champ : message » ; `vide` nomme le champ d'une erreur à la racine.
export function problemesZod(schema: z.ZodType, valeur: unknown, erreur: z.ZodError, vide = "corps"): Texte[] {
  const en = (schema.safeParse(valeur, { error: z.locales.en().localeError }).error?.issues ?? []).map((i) => i.message)
  return erreur.issues.map((i, k) => http.champ(i.path.join(".") || vide, t(i.message, MESSAGES_EN[i.message] ?? en[k])))
}

export async function parse<T extends z.ZodType>(req: { json(): Promise<unknown> }, schema: T): Promise<z.infer<T>> {
  const corps = await req.json().catch(() => undefined)
  const r = schema.safeParse(corps)
  if (!r.success) throw new HttpError(400, problemesZod(schema, corps, r.error))
  return r.data
}

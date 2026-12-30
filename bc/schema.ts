import { schema as m } from "./messages/schema.ts"
import { t } from "./messages.ts"
import type { Texte } from "./messages.ts"
import { erreur } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"

const UNITS = ["g", "ml", "piece", "cs", "cc"]

// Le menu est écrit par un LLM : chaque champ manquant ou mal typé doit bloquer, jamais passer en NaN.
export function menuErrors(input: unknown): Probleme[] {
  const e: Probleme[] = []
  const need = (ok: boolean, path: string, what: Texte) => ok || e.push(erreur("schéma", t(`${path} : ${what.fr}`, `${path}: ${what.en}`)))
  const isObj = (x: unknown): x is Record<string, any> => typeof x === "object" && x !== null && !Array.isArray(x)
  const text = (x: unknown, path: string) => need(typeof x === "string" && x.trim() !== "", path, m.texte())
  const int = (x: unknown, path: string, min: number, max = Infinity) =>
    need(Number.isInteger(x) && (x as number) >= min && (x as number) <= max, path, m.entier(min, max))
  const positive = (x: unknown, path: string) => need(typeof x === "number" && Number.isFinite(x) && x > 0, path, m.positif())
  const lines = (xs: unknown, path: string) => {
    if (!Array.isArray(xs)) return need(false, path, m.liste())
    xs.forEach((l, i) => {
      if (!isObj(l)) return need(false, `${path}[${i}]`, m.objet())
      text(l.nom, `${path}[${i}].nom`)
      positive(l.qte, `${path}[${i}].qte`)
      need(UNITS.includes(l.unite), `${path}[${i}].unite`, m.uneDe(UNITS))
    })
  }
  if (!isObj(input)) return [erreur("schéma", m.menuObjet())]
  need(typeof input.semaine === "string" && /^\d{4}-W\d{2}$/.test(input.semaine), "semaine", m.semaine())
  if (!isObj(input.params)) need(false, "params", m.objet())
  else {
    int(input.params.portions, "params.portions", 1)
    int(input.params.plats, "params.plats", 1)
    positive(input.params.budget, "params.budget")
  }
  if (input.decalage !== undefined) int(input.decalage, "decalage", -6, 2)
  if (input.premier_repas !== undefined)
    need(isObj(input.premier_repas) && Number.isInteger(input.premier_repas.jour) && input.premier_repas.jour >= 1 && input.premier_repas.jour <= 7 && ["midi", "soir"].includes(input.premier_repas.moment), "premier_repas", m.objet())
  if (input.depart !== undefined) int(input.depart, "depart", 1, 7)
  if (input.signature !== undefined) need(typeof input.signature === "string", "signature", m.texte())
  if (input.non_couverts !== undefined)
    need(
      Array.isArray(input.non_couverts) &&
        input.non_couverts.every((x: any) => isObj(x) && Number.isInteger(x.jour) && x.jour >= 1 && x.jour <= 7 && ["midi", "soir"].includes(x.moment) && Array.isArray(x.mangeurs)),
      "non_couverts",
      m.nonCouverts(),
    )
  if (!Array.isArray(input.plats) || input.plats.length === 0) need(false, "plats", m.listeNonVide())
  else
    input.plats.forEach((p: unknown, i: number) => {
      const at = `plats[${i}]`
      if (!isObj(p)) return need(false, at, m.objet())
      for (const k of ["id", "nom", "cuisine"]) text(p[k], `${at}.${k}`)
      int(p.portions, `${at}.portions`, 1)
      // un plat planifié (parts) que personne ne mange n'a aucun service
      if (!Array.isArray(p.jours) || (p.jours.length === 0 && p.parts === undefined)) need(false, `${at}.jours`, m.listeNonVide())
      else p.jours.forEach((j: unknown, k: number) => int(j, `${at}.jours[${k}]`, 1, 7))
      const parService = (k: string, ok: (x: unknown) => boolean) =>
        p[k] === undefined || need(Array.isArray(p[k]) && p[k].length === p.jours?.length && p[k].every(ok), `${at}.${k}`, m.parJour())
      parService("repas", (x) => x === "midi" || x === "soir")
      parService("parts", (x) => typeof x === "number" && x > 0 && Number.isInteger(x * 2))
      parService("mangeurs", (x) => Array.isArray(x) && x.every((id) => typeof id === "string"))
      if (p.froid !== undefined) need(typeof p.froid === "boolean", `${at}.froid`, m.booleen())
      if (p.jour_cuisson !== undefined) int(p.jour_cuisson, `${at}.jour_cuisson`, 1, 7)
      int(p.frigo_jours, `${at}.frigo_jours`, 0)
      need(typeof p.congelable === "boolean", `${at}.congelable`, m.booleen())
      lines(p.ingredients, `${at}.ingredients`)
    })
  if (input.preparations !== undefined) {
    if (!Array.isArray(input.preparations)) need(false, "preparations", m.liste())
    else
      input.preparations.forEach((r: unknown, i: number) => {
        const at = `preparations[${i}]`
        if (!isObj(r)) return need(false, at, m.objet())
        text(r.id, `${at}.id`)
        text(r.nom, `${at}.nom`)
        int(r.frigo_jours, `${at}.frigo_jours`, 0)
        need(typeof r.congelable === "boolean", `${at}.congelable`, m.booleen())
        lines(r.ingredients, `${at}.ingredients`)
        if (!isObj(r.repartition)) need(false, `${at}.repartition`, m.objet())
        else
          for (const [k, f] of Object.entries(r.repartition))
            need(typeof f === "number" && f > 0 && f <= 1, `${at}.repartition.${k}`, m.fraction())
      })
  }
  if (input.session !== undefined) {
    if (!Array.isArray(input.session)) need(false, "session", m.liste())
    else
      input.session.forEach((st: unknown, i: number) => {
        const at = `session[${i}]`
        if (!isObj(st)) return need(false, at, m.objet())
        text(st.texte, `${at}.texte`)
        need(typeof st.min === "number" && Number.isFinite(st.min) && st.min >= 0, `${at}.min`, m.nombrePositifOuNul())
        need(Array.isArray(st.pour) && st.pour.every((x: unknown) => typeof x === "string"), `${at}.pour`, m.listeIds())
      })
  }
  return e
}

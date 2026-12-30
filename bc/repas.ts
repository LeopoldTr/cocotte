import { momentT, nomDuJourT } from "./calendrier.ts"
import { msgCheck as msg } from "./messages/check.ts"
import { sansParentheses } from "./messages/regimes.ts"
import { t } from "./messages.ts"
import type { Texte } from "./messages.ts"
import { alerte, erreur } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"
import { creneau } from "./echange.ts"
import { servicesDe } from "./passe.ts"
import { ecarts } from "./regimes.ts"
import type { Catalog, Data, Mangeur, Menu, Personne } from "./types.ts"

type NonCouvert = NonNullable<Menu["non_couverts"]>[number]

const uniques = (xs: Texte[]) => [...new Map(xs.map((x) => [x.fr, x])).values()]
const joint = (xs: Texte[], sep: string) => t(xs.map((x) => x.fr).join(sep), xs.map((x) => x.en).join(sep))

// pour chaque plat de la sélection, pourquoi cette personne ne peut pas le manger (vide : elle le peut)
const raisons = (m: Menu, d: Data, p: Personne) => m.plats.filter((pl) => !pl.retire).map((pl) => ecarts(pl.ingredients, [p], d.catalog).flatMap((x) => (x.type === "exclu" ? [sansParentheses(x.motif)] : [])))

// un repas à venir sert à quelqu'un un plat que son régime ou ses goûts interdisent maintenant
export const sertInterdit = (m: Menu, personnes: Mangeur[], cat: Catalog, debut: number) =>
  m.plats.some((p) => {
    const ids = new Set(servicesDe(p).filter((x) => creneau(x.r) >= debut).flatMap((x) => x.mangeurs))
    // une semaine importée n'a ni mangeurs ni ingrédients
    return personnes.filter((q) => ids.has(q.id)).some((q) => ecarts(p.ingredients, [q], cat).some((x) => x.type === "exclu"))
  })

// ceux d'un repas sans plat à qui rien ne convient (avec pourquoi), et ceux à qui il manque seulement des portions
function sansPlatDe(m: Menu, d: Data, nc: NonCouvert) {
  const parId = new Map((d.foyer.personnes ?? []).map((p) => [p.id, p]))
  const sans: Texte[] = []
  const courts: string[] = []
  for (const p of nc.mangeurs.flatMap((id) => parId.get(id) ?? [])) {
    const motifs = raisons(m, d, p)
    const pourquoi = uniques(motifs.flat())
    if (motifs.every((x) => x.length)) sans.push(t(`${p.nom} (${pourquoi.map((x) => x.fr).join(", ")})`, `${p.nom} (${pourquoi.map((x) => x.en).join(", ")})`))
    else courts.push(p.nom)
  }
  return { sans, courts }
}

// bloquant pour ceux à qui rien ne convient, une alerte pour ceux à qui il manque seulement des portions
function repasManquant(m: Menu, d: Data, nc: NonCouvert): Probleme[] {
  const [jour, moment] = [nomDuJourT(m, nc.jour), momentT(nc.moment)]
  const quand = t(`${jour.fr} ${moment.fr}`, `${jour.en} ${moment.en}`)
  const { sans, courts } = sansPlatDe(m, d, nc)
  return [...(sans.length ? [erreur("repas", msg.rienPour(quand, joint(sans, ", ")))] : []), ...(courts.length ? [alerte("repas", msg.rienDePrevu(quand, courts.join(", ")))] : [])]
}

export function repasSansPlat(m: Menu, d: Data) {
  const problemes = (m.non_couverts ?? []).filter((nc) => creneau(nc) >= (d.debut ?? 0)).flatMap((nc) => repasManquant(m, d, nc))
  return { errors: problemes.filter((p) => p.bloquante), warnings: problemes.filter((p) => !p.bloquante) }
}

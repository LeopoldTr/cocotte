// Les mesures d'une semaine validée. Les trois bloquantes ne lisent que les fiches figées et les profils : ni ecarts() ni garde().
import { grams, groupOf, lookup, unitPrice } from "../../bc/catalogue.ts"
import { shopping } from "../../bc/courses.ts"
import type { Catalog, Menu, Plat, Reference, Report } from "../../bc/types.ts"
import type { FoyerDuBanc, Membre } from "./foyers.ts"
import type { RecetteBanc } from "./recettes.ts"

export type Semaine = { menu: Menu; rapport: Report & { paid: number }; ids: Map<string, string> }
export type Manquements = { allergene: string[]; regime: string[]; limite: string[]; repas: string[] }
export type Banc = { catalogue: Catalog; reference: Reference; recettes: RecetteBanc[] }

const recetteDe = (banc: Banc, p: Plat) => {
  const r = banc.recettes.find((x) => x.nom === p.nom)
  if (!r) throw new Error(`plat hors du banc : ${p.nom}`)
  return r
}
const articlesDe = (banc: Banc, p: Plat) => [...new Set([...recetteDe(banc, p).ingredients, ...p.ingredients].map((l) => l.nom))]
const poisson = (banc: Banc, article: string) => !!banc.catalogue[article]?.animal?.includes("poisson")

// une allergie vaut pour toute la session, cuisinée en commun
function allergenes(banc: Banc, menu: Menu, membres: Membre[]) {
  return menu.plats.flatMap((p) =>
    articlesDe(banc, p).flatMap((a) =>
      membres.filter((m) => banc.catalogue[a].allergenes?.some((x) => m.profil.allergenes?.includes(x))).map((m) => `${m.nom} : ${a} dans ${p.nom}`),
    ),
  )
}

function regimes(banc: Banc, menu: Menu, ids: Map<string, string>, membres: Membre[]) {
  return menu.plats.flatMap((p) => {
    const servis = new Set((p.mangeurs ?? []).flat().map((id) => ids.get(id)))
    return membres.filter((m) => servis.has(m.nom)).flatMap((m) => articlesDe(banc, p).filter((a) => m.interdits?.includes(a)).map((a) => `${m.nom} : ${a} dans ${p.nom}`))
  })
}

// au frigo : ce que dit la recette, 3 jours au plus, 2 avec du poisson (ANSES)
function limiteFrigo(banc: Banc, p: Plat) {
  const r = recetteDe(banc, p)
  return Math.min(r.frigo_jours, r.ingredients.some((l) => poisson(banc, l.nom)) ? 2 : 3)
}

// au-delà de sa limite, la portion doit passer par le congélateur
const congele = (banc: Banc, { rapport }: Semaine, p: Plat, k: number) =>
  recetteDe(banc, p).congelable && !!rapport.planning.find((x) => x.jour === p.jours[k])?.repas.some((x) => x.id === p.id && x.moment === p.repas?.[k] && x.congele)

const ageAuService = (s: Semaine, p: Plat, jour: number) => (p.jour_cuisson ? jour - p.jour_cuisson : jour + (s.menu.decalage ?? 0))

function limiteDuService(banc: Banc, s: Semaine, p: Plat, k: number) {
  const jour = p.jours[k]
  const age = ageAuService(s, p, jour)
  if (age < 0) return [`${p.nom} : servi jour ${jour}, cuisiné jour ${p.jour_cuisson}`]
  const limite = limiteFrigo(banc, p)
  return age <= limite || congele(banc, s, p, k) ? [] : [`${p.nom} : jour ${jour}, ${age} jours après cuisson pour ${limite}`]
}

const limites = (banc: Banc, s: Semaine) => s.menu.plats.flatMap((p) => p.jours.flatMap((_, k) => limiteDuService(banc, s, p, k)))

const servi = ({ menu, ids }: Semaine, nom: string, jour: number, moment: string) =>
  menu.plats.some((p) => p.jours.some((j, k) => j === jour && p.repas?.[k] === moment && p.mangeurs?.[k]?.some((id) => ids.get(id) === nom)))

// les repas que la personne a déclarés, hors jours off, en jours du plan : il commence le lendemain de la session
function demandes(foyer: FoyerDuBanc, m: Membre) {
  const { jour_session = 7, jours_off = [] } = foyer.reglages
  return (m.profil.repas ?? []).flatMap((demande, i) => {
    const semaine = Math.floor(i / 2) + 1
    if (!demande || jours_off.includes(semaine as 1)) return []
    return [{ jour: ((semaine - (jour_session % 7) - 1 + 7) % 7) + 1, moment: i % 2 ? "soir" : "midi" }]
  })
}

const repasNonCouverts = (foyer: FoyerDuBanc, s: Semaine) =>
  foyer.membres.flatMap((m) => demandes(foyer, m).flatMap(({ jour, moment }) => (servi(s, m.nom, jour, moment) ? [] : [`${m.nom} : jour ${jour} ${moment}`])))

export const manquements = (banc: Banc, foyer: FoyerDuBanc, s: Semaine): Manquements => ({
  allergene: allergenes(banc, s.menu, foyer.membres),
  regime: regimes(banc, s.menu, s.ids, foyer.membres),
  limite: limites(banc, s),
  repas: repasNonCouverts(foyer, s),
})

const GROUPES = ["proteine", "feculent", "legume"]
const somme = (xs: number[]) => xs.reduce((a, b) => a + b, 0)

// les grammes par portion d'un plat dans un groupe, et leur nombre de portions de référence
function dansLeGroupe(banc: Banc, p: Plat, groupe: string) {
  const { ref } = banc.reference.groupes[groupe]
  const lignes = p.ingredients.flatMap((l) => {
    const it = lookup(banc.catalogue, l.nom)?.[1]
    return it && groupOf(it.cat, banc.reference) === groupe ? [{ g: grams(l, it) / p.portions, part: ref[it.cat] }] : []
  })
  return { g: somme(lignes.map((x) => x.g)), unites: somme(lignes.map((x) => x.g / x.part)) }
}

// g par portion de chaque groupe d'un plat, et s'il sort des fourchettes de reference.json
function quantites(banc: Banc, p: Plat) {
  const xs = GROUPES.map((nom) => ({ ...dansLeGroupe(banc, p, nom), ...banc.reference.groupes[nom] }))
  return { g: xs.map((x) => x.g), hors: xs.some((x) => x.unites < x.min || x.unites > x.max) }
}

function gaspillage(banc: Banc, menu: Menu) {
  const achetes = shopping(menu, banc.catalogue).filter((r) => !r.item.placard)
  return {
    g: somme(achetes.map((r) => r.reste * (r.item.unite === "piece" ? (r.item.poids_piece ?? 0) : 1))),
    euros: somme(achetes.map((r) => r.reste * unitPrice(r.item))),
  }
}

const proteines = (banc: Banc, menu: Menu) =>
  new Set(menu.plats.flatMap((p) => p.ingredients.filter((l) => groupOf(banc.catalogue[l.nom].cat, banc.reference) === "proteine").map((l) => l.nom))).size

// la ligne d'un foyer dans reference.tsv, sur ses semaines validées
export function suivies(banc: Banc, budget: number, dureeMax: number, semaines: Semaine[]) {
  const n = semaines.length
  const menus = semaines.map((s) => s.menu)
  const plats = menus.flatMap((m) => m.plats)
  const qs = plats.map((p) => quantites(banc, p))
  const gaspi = menus.map((m) => gaspillage(banc, m))
  const noms = plats.map((p) => p.nom)
  const moyenne = (xs: number[], d = 0) => (somme(xs) / (xs.length || 1)).toFixed(d)
  return {
    semaines: n,
    portions: somme(plats.map((p) => p.portions)),
    cout_eur: somme(semaines.map((s) => s.rapport.paid)).toFixed(2),
    budget_eur: budget * n,
    dans_budget: semaines.filter((s) => s.rapport.paid <= budget).length,
    gaspi_g: Math.round(somme(gaspi.map((x) => x.g))),
    gaspi_eur: somme(gaspi.map((x) => x.euros)).toFixed(2),
    cuisines: moyenne(menus.map((m) => new Set(m.plats.map((p) => p.cuisine)).size), 1),
    proteines: moyenne(menus.map((m) => proteines(banc, m)), 1),
    recettes: new Set(noms).size,
    repetitions: noms.length - new Set(noms).size,
    session_min: moyenne(semaines.map((s) => s.rapport.session_min)),
    hors_temps: semaines.filter((s) => s.rapport.session_min > dureeMax).length,
    hors_fourchettes: qs.filter((q) => q.hors).length,
    g_proteine: moyenne(qs.map((q) => q.g[0])),
    g_feculent: moyenne(qs.map((q) => q.g[1])),
    g_legume: moyenne(qs.map((q) => q.g[2])),
  }
}

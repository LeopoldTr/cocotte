import { mondayOf, nomDuJour, nomDuJourT } from "./calendrier.ts"
import { effective, grams, groupOf, itemErrors, lookup, toUnit, unitPrice } from "./catalogue.ts"
import { DAY, EPS, duplicates, has, norm, num, round2, short } from "./commun.ts"
import { ageAuJour, avantCuisson, garde, partDe } from "./conservation.ts"
import { soirsMalChoisis } from "./soirs.ts"
import { EMBALLES, aLaCoupe, achatDe, amount, conseil, cuilleres, dishCost, shopping } from "./courses.ts"
import { dishNutrition, horsBornes } from "./nutrition.ts"
import { aVerifier, ecarts, ecartsRecette } from "./regimes.ts"
import type { Ecart } from "./regimes.ts"
import { msgCheck as msg } from "./messages/check.ts"
import type { Texte } from "./messages.ts"
import { repasSansPlat } from "./repas.ts"
import { alerte, enClair, erreur, uniques } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"
import { ingredientsEtapes, mentionsSession } from "./mentions.ts"
import { menuErrors } from "./schema.ts"
import { ordonnancer, sessionErrors } from "./session.ts"
import { NUTRIENTS } from "./types.ts"
import type { Data, Item, Menu, Nutrition, Personne, Plat, Report, Result } from "./types.ts"

const EMPTY_REPORT: Report = { courses: [], placard: [], restes: [], repartition: [], planning: [], congelateur: [], nutrition: [], nutrition_jour: [], couts: [], session_min: 0, ingredients_etapes: [] }
const MAX_FRIDGE_DAYS = 4
// ≈ 100 g de viande ou de poisson par part (référence 130 g)
const VIANDE_MIN = 0.75
// charcuteries qui parfument un plat de légumineuses sans en être la viande
const ASSAISONNEMENT = /^(chorizo|lardon|jambon cru|jambon en dés)/

// ceux à qui le plat reste à servir ; null si le menu ne le dit pas
const aVenir = (p: Plat, k: number, debut = 0) => (p.jours[k] - 1) * 2 + Number(p.repas?.[k] === "soir") >= debut
const aServir = (p: Plat, debut?: number) => (p.mangeurs ? new Set(p.mangeurs.filter((_, k) => aVenir(p, k, debut)).flat()) : null)

const allergie = ({ motif, article, mention, annule, qui }: Ecart, recette: string): Texte => {
  if (!mention) return msg.allergene(motif, article, recette, qui)
  return annule?.length ? msg.allergeneNie(motif, mention, annule, recette, qui) : msg.allergeneEcrit(motif, mention, recette, qui)
}

export function check(m: Menu, d: Data): Result {
  const schema = menuErrors(m)
  if (schema.length) return { errors: schema, warnings: [], out: ["MENU INVALIDE", ...schema.map((x) => `- ${enClair(x)}`)].join("\n"), paid: 0, ...EMPTY_REPORT }
  const errors: Probleme[] = []
  const warnings: Probleme[] = []
  const preps = m.preparations ?? []
  const platIds = new Set(m.plats.map((p) => p.id))
  // les exclusions de tout le foyer (CLI) comptent comme une personne de plus
  const personnes: Personne[] = [...(d.foyer.personnes ?? []), { nom: "le foyer", regime: "omnivore", sans_porc: false, allergenes: [], exclus: d.foyer.exclus, a_eviter: d.foyer.a_eviter }]

  for (const r of [...preps, ...m.plats]) {
    for (const l of r.ingredients) {
      const found = lookup(d.catalog, l.nom)
      if (!found) {
        errors.push(erreur("catalogue", msg.ingredientInconnu(l.nom, r.nom)))
        continue
      }
      const [key, it] = found
      errors.push(...itemErrors(key, it, d.reference))
      if (toUnit(l, it) === null) errors.push(erreur("catalogue", msg.uniteIncompatible(l.unite, key, r.nom)))
    }
    // une allergie vaut pour toute la session ; un régime ou un « ne mange pas », pour ceux à qui le plan sert encore le plat (tout le monde dans un ancien menu)
    const servis = "jours" in r ? aServir(r, d.debut) : null
    const convives = personnes.filter((p) => !servis || !p.id || servis.has(p.id))
    for (const x of [
      ...ecartsRecette({ ...r, etapes: (m.session ?? []).filter((st) => st.pour.includes(r.id)) }, personnes, d.catalog).filter((x) => x.type === "allergene" || x.type === "etiquette"),
      ...ecarts(r.ingredients, convives, d.catalog).filter((x) => x.type === "exclu" || x.type === "a_eviter"),
    ]) {
      if (x.type === "allergene") errors.push(erreur("allergene", allergie(x, r.nom)))
      else if (x.type === "exclu") errors.push(erreur("exclu", msg.exclu(r.nom, x.article, x.qui, x.motif)))
      else if (x.type === "a_eviter") warnings.push(alerte("à éviter", msg.aEviter(r.nom, x.article, x.qui, x.motif)))
      else warnings.push(alerte("étiquette", msg.etiquette(x.motif, x.article, r.nom)))
    }
  }

  for (const p of m.plats) {
    if (!(p.portions > 0)) {
      errors.push(erreur("portions", msg.portionsNulles(p.nom, p.portions)))
      continue
    }
    const units: Record<string, number> = {}
    const parCat: Record<string, number> = {}
    for (const l of effective(m, p)) {
      const found = lookup(d.catalog, l.nom)
      const group = found && groupOf(found[1].cat, d.reference)
      if (!found || !group) continue
      const u = grams(l, found[1]) / d.reference.groupes[group].ref[found[1].cat]
      units[group] = (units[group] ?? 0) + u
      if (!ASSAISONNEMENT.test(found[0])) parCat[found[1].cat] = (parCat[found[1].cat] ?? 0) + u
    }
    // la viande coupée de légumineuses pour économiser (lasagnes à 50 g de bœuf par part) : une vraie portion, ou un plat végétarien
    const animale = ((parCat.viande ?? 0) + (parCat.viande_os ?? 0) + (parCat.poisson ?? 0)) / p.portions
    if (animale > 0 && animale < VIANDE_MIN && (parCat.legumineuse_seche ?? 0) + (parCat.legumineuse_cuite ?? 0) > 0)
      errors.push(erreur("portions", msg.viandeCoupee(p.nom, animale, VIANDE_MIN)))
    for (const [g, { min, max }] of Object.entries(d.reference.groupes)) {
      const u = (units[g] ?? 0) / p.portions
      if (u === 0) warnings.push(alerte("portions", msg.groupeAbsent(p.nom, g)))
      else if (!(min <= u && u <= max)) {
        errors.push(erreur("portions", u < min ? msg.groupeHorsBornes(p.nom, g, u, "min", min) : msg.groupeHorsBornes(p.nom, g, u, "max", max)))
      }
    }
  }

  const total = m.plats.reduce((s, p) => s + p.portions, 0)
  if (total !== m.params.portions) errors.push(erreur("structure", msg.totalPortions(total, m.params.portions)))
  if (m.plats.length !== m.params.plats) errors.push(erreur("structure", msg.totalPlats(m.plats.length, m.params.plats)))
  // une alerte seulement : un foyer qui aime une cuisine peut en manger deux plats
  for (const c of duplicates(m.plats.map((p) => norm(p.cuisine)))) warnings.push(alerte("variété", msg.cuisineDouble(c)))
  for (const p of m.plats) {
    if (!d.foyer.cuisines.some((c) => norm(c) === norm(p.cuisine))) warnings.push(alerte("structure", msg.cuisineHorsRotation(p.cuisine, p.nom)))
    if (!p.parts && !(p.jours?.length > 0)) errors.push(erreur("structure", msg.joursManquants(p.nom)))
  }
  for (const imp of m.params.imposes ?? []) {
    if (!m.plats.some((p) => has(p.nom, imp) || p.ingredients.some((l) => has(l.nom, imp)))) errors.push(erreur("structure", msg.platImposeAbsent(imp)))
  }
  for (const id of duplicates([...m.plats, ...preps].map((r) => r.id))) errors.push(erreur("structure", msg.idEnDouble(id)))
  for (const prep of preps) {
    for (const id of Object.keys(prep.repartition)) {
      if (!platIds.has(id)) errors.push(erreur("structure", msg.repartitionVers(prep.nom, id)))
    }
    const sum = Object.values(prep.repartition).reduce((s, f) => s + f, 0)
    if (!(sum <= 1 + EPS)) errors.push(erreur("structure", msg.repartitionTrop(prep.nom, sum)))
    else if (sum < 1 - EPS) warnings.push(alerte("structure", msg.repartitionReste(prep.nom, sum)))
  }

  const recent = new Map<string, string>()
  const weeksAgo = (week: string) => Math.round((mondayOf(m.semaine).getTime() - mondayOf(week).getTime()) / (7 * DAY))
  const window = d.history.filter((h) => weeksAgo(h.semaine) >= 1 && weeksAgo(h.semaine) <= d.foyer.anti_repetition_semaines)
  for (const h of window) for (const p of h.plats) if (p.fait !== false) recent.set(norm(p.nom), h.semaine)
  for (const p of m.plats) {
    const week = recent.get(norm(p.nom))
    if (week) errors.push(erreur("historique", msg.dejaFait(p.nom, week)))
  }

  const recipes = new Map<string, string>([...m.plats, ...preps].map((r) => [r.id, r.nom]))
  const jourDuPlan = (j: number) => nomDuJour(m, j)
  const jourDuPlanT = (j: number) => nomDuJourT(m, j)
  const freeze: string[] = []
  const dec = m.decalage ?? 0
  const frais = (p: Plat, j: number) => ageAuJour(p, j, m) <= garde(p, d.catalog)
  for (const p of m.plats) {
    if (p.frigo_jours > MAX_FRIDGE_DAYS) errors.push(erreur("conservation", msg.frigoJours(p.nom, p.frigo_jours, MAX_FRIDGE_DAYS)))
    // chaque service congelé sort la veille au soir, avec ses seules portions (à consommer dans les 24 h)
    const sorties = new Map<string, number>()
    // un repas déjà mangé ne se corrige plus : il ne bloque pas la suite de la semaine
    const bloque = (k: number, e: Probleme) => aVenir(p, k, d.debut) && errors.push(e)
    p.jours.forEach((j, k) => {
      if (avantCuisson(p, j, p.repas?.[k])) bloque(k, erreur("conservation", msg.serviAvantCuisson(p.nom, jourDuPlanT(j), jourDuPlanT(p.jour_cuisson as number))))
      if (frais(p, j)) return
      if (!p.congelable) return bloque(k, erreur("conservation", msg.serviTropTard(p.nom, jourDuPlanT(j), garde(p, d.catalog))))
      const cle = `${j}|${p.repas?.[k] ?? ""}`
      sorties.set(cle, (sorties.get(cle) ?? 0) + partDe(p, k))
    })
    for (const [cle, n] of sorties) {
      const [j, moment] = cle.split("|")
      freeze.push(`${p.nom} : ${short(n)} portion${n >= 2 ? "s" : ""} pour ${jourDuPlan(+j)}${moment ? ` ${moment}` : ""} → sortir ${jourDuPlan(+j - 1)} soir`)
    }
    const trop = p.parts ? p.portions - p.parts.reduce((s, x) => s + x, 0) : 0
    if (trop > EPS) warnings.push(alerte("portions", msg.portionsDeTrop(p.nom, trop)))
  }
  // Une prépa congelable part au congélo avec un plat congelé ; sinon elle est servie depuis le frigo le jour du repas.
  for (const prep of preps) {
    for (const p of m.plats.filter((p) => prep.repartition[p.id])) {
      for (const j of new Set(p.jours)) {
        if (j + dec <= prep.frigo_jours) continue
        if (!prep.congelable) errors.push(erreur("conservation", msg.prepTropTard(prep.nom, p.nom, jourDuPlanT(j), prep.frigo_jours)))
        else if (frais(p, j)) freeze.push(`${prep.nom} (portion ${p.nom}) : ${jourDuPlan(j)} → congeler après la session, sortir au frigo ${jourDuPlan(j - 1)} soir`)
      }
    }
  }
  warnings.push(...soirsMalChoisis(m, d))
  const sansPlat = repasSansPlat(m, d)
  errors.push(...sansPlat.errors)
  warnings.push(...sansPlat.warnings)

  const session = m.session ?? []
  // une recette cuisinée le soir de son jour ne s'ajoute pas à la session : la durée est celle du plus long jour en cuisine
  const cuisson = new Map(m.plats.map((p) => [p.id, p.jour_cuisson ?? 0]))
  const parJour = Map.groupBy(session, (st) => cuisson.get(st.pour[0]) ?? 0)
  const minutes = Math.max(0, ...[...parJour.values()].map((xs) => ordonnancer(xs, d.foyer.cuisiniers ?? 1).duree))
  errors.push(...sessionErrors(m, d.catalog))
  if (!(minutes <= d.foyer.session_max_min)) errors.push(erreur("session", msg.dureeSession(minutes, d.foyer.session_max_min)))
  for (const st of session) for (const id of st.pour) if (!recipes.has(id)) errors.push(erreur("session", msg.etapeRecetteInconnue(st.texte.slice(0, 40), id)))
  const libres = new Set((d.reference.libres ?? []).map((n) => lookup(d.catalog, n)?.[0]))
  const mentions = mentionsSession(m, d.catalog, d.reference)
  mentions.forEach((ms, i) => {
    const st = session[i]
    for (const x of ms) if (!x.sorti && !x.libre) warnings.push(alerte("session", msg.mentionAbsente(i + 1, st.pour.map((id) => recipes.get(id) ?? id).join(", "), x.key)))
  })
  const ingredients_etapes = ingredientsEtapes(mentions)
  const cooked = new Set(session.flatMap((st) => st.pour))
  for (const [id, nom] of recipes) if (!cooked.has(id)) warnings.push(alerte("session", msg.recetteSansEtape(nom)))

  const gratuits = new Set((d.reference.gratuits ?? []).map((n) => lookup(d.catalog, n)?.[0]))
  const rows = shopping(m, d.catalog, aLaCoupe(d.foyer)).filter((r) => !gratuits.has(r.nom))
  const bought = rows.filter((r) => !r.item.placard)
  const restes: Report["restes"] = []
  for (const r of bought) {
    const pack = r.pack
    if (!(pack && r.reste >= pack / 2 && r.reste * unitPrice(r.item) >= 1)) continue
    warnings.push(alerte("reste", msg.reste(r.nom, amount(r.reste, r.item), r.reste * unitPrice(r.item), amount(pack, r.item))))
    restes.push({ nom: r.nom, quantite: amount(r.reste, r.item), conseil: conseil(r.item) })
  }
  const paid = round2(bought.reduce((s, r) => s + r.cost, 0))
  if (!(paid <= m.params.budget)) errors.push(erreur("budget", msg.budget(paid, m.params.budget)))

  const couts = m.plats.map((p) => {
    const cost = dishCost(m, p, d.catalog)
    return { plat: p.nom, total: round2(cost), portion: round2(cost / p.portions) }
  })
  // à mettre de côté : ce qui se partage entre plusieurs recettes ou plusieurs plats, en quantité utilisée (pas le paquet) ; sel, poivre et eau à volonté
  const partage = (r: (typeof rows)[number]) =>
    Object.keys(r.parts).length > 1 || Object.keys(r.parts).some((id) => Object.keys(preps.find((x) => x.id === id)?.repartition ?? {}).length > 1)
  const repartition = rows
    .filter((r) => !libres.has(r.nom) && partage(r))
    .map((r) => ({
      nom: r.nom,
      total: amount(r.need - r.deja, r.item),
      parts: Object.entries(r.parts).map(([id, q]) => {
        const prep = preps.find((x) => x.id === id)
        return {
          id,
          recette: recipes.get(id) ?? id,
          quantite: amount(q, r.item),
          plats: prep ? Object.entries(prep.repartition).map(([pid, f]) => ({ plat: recipes.get(pid) ?? pid, quantite: amount(q * f, r.item) })) : [],
        }
      }),
      reste: r.reste > EPS && !r.item.placard ? amount(r.reste, r.item) : null,
    }))
  // une part de prépa éclate en ses plats (leur fraction de la part) ; une part de plat se garde telle quelle
  const parPlats = (id: string, q: number) => {
    const prep = preps.find((x) => x.id === id)
    return prep ? Object.entries(prep.repartition).map(([pid, f]) => [pid, q * f] as const) : [[id, q] as const]
  }
  // pour la vue « par recette » : même article vu depuis chaque plat qui le consomme, en sa propre quantité
  const parRecette = (r: (typeof rows)[number]) => {
    const totals = new Map<string, number>()
    for (const [pid, q] of Object.entries(r.parts).flatMap(([id, q]) => parPlats(id, q))) totals.set(pid, (totals.get(pid) ?? 0) + q)
    return [...totals].map(([pid, q]) => ({ recette: recipes.get(pid) ?? pid, quantite: amount(q, r.item) }))
  }
  // les allergies pour un produit emballé (traces) ou une fiche apprise sans allergènes, les origines interdites pour une fiche apprise sans origine
  const { allergies, origines } = aVerifier(personnes)
  // sel, poivre et eau (références libres) n'ont rien à cacher : une ligne « vérifier » de plus noierait les autres
  const libresCourses = new Set((d.reference.libres ?? []).map((n) => lookup(d.catalog, n)?.[0]))
  const verifier = (nom: string, it: Item) =>
    libresCourses.has(nom) ? [] : [...new Set([...(EMBALLES.includes(it.rayon) || (it.appris && !it.allergenes) ? allergies : []), ...(it.appris && !it.animal ? origines : [])])]
  const courses = bought.map((r) => ({
    rayon: r.item.rayon,
    nom: r.nom,
    besoin: amount(r.need, r.item),
    achat: achatDe(r),
    surplus: r.reste > EPS,
    cout: r.cost,
    verifier: verifier(r.nom, r.item),
    recettes: parRecette(r),
  }))
  const placard = rows
    .filter((r) => r.item.placard)
    .map((r) => ({
      rayon: r.item.rayon,
      nom: r.nom,
      quantite: amount(r.need, r.item) + cuilleres(r.need, r.item),
      achat: achatDe(r),
      cout: r.cost,
      verifier: verifier(r.nom, r.item),
      recettes: parRecette(r),
    }))
  const budgetNote = m.params.budget !== d.foyer.budget_max ? ` (foyer : ${num(d.foyer.budget_max)} €)` : ""

  const nutrition: Report["nutrition"] = []
  for (const p of m.plats) {
    const { values: sum, missing } = dishNutrition(m, p, d)
    for (const key of missing) warnings.push(alerte("nutrition", msg.sansCiqual(key, p.nom)))
    nutrition.push({ plat: p.nom, portion: sum })
    warnings.push(...horsBornes(p.nom, sum, d.reference.nutrition))
  }
  const DAYS_1_7 = [1, 2, 3, 4, 5, 6, 7]
  const nutrition_jour = DAYS_1_7.flatMap((jour) => {
    const total = Object.fromEntries(NUTRIENTS.map((n) => [n, 0])) as Nutrition
    let meals = 0
    m.plats.forEach((p, i) => {
      for (const j of p.jours ?? []) if (j === jour) (meals++, NUTRIENTS.forEach((n) => (total[n] += nutrition[i].portion[n])))
    })
    return meals ? [{ jour, total }] : []
  })
  const tous = (d.foyer.personnes ?? []).flatMap((p) => p.id ?? [])
  const auCongelateur = (p: Plat, j: number) => p.congelable && !frais(p, j)
  const planning = DAYS_1_7.flatMap((jour) => {
    const repas = m.plats
      .flatMap((p) =>
        p.jours.flatMap((j, k) => (j === jour ? [{ moment: p.repas?.[k] ?? null, id: p.id, plat: p.nom, parts: partDe(p, k), mangeurs: p.mangeurs?.[k] ?? tous, congele: auCongelateur(p, j) }] : [])),
      )
      .sort((a, b) => (a.moment === "midi" ? 0 : 1) - (b.moment === "midi" ? 0 : 1))
    return repas.length ? [{ jour, repas }] : []
  })

  const uniqErrors = uniques(errors)
  const uniqWarnings = uniques(warnings)
  const dayName = (day: number) => jourDuPlan(day).slice(0, 3).replace(/^./, (c) => c.toUpperCase())
  const nutritionLine = (v: Nutrition) =>
    `${Math.round(v.kcal)} kcal · P ${num(v.proteines, 1)} g · G ${num(v.glucides, 1)} g · L ${num(v.lipides, 1)} g (AGS ${num(v.ags, 1)} g) · fibres ${num(v.fibres, 1)} g · sel ${num(v.sel, 1)} g`
  const list = (title: string, xs: string[]) => (xs.length ? [`${title} (${xs.length})`, ...xs.map((x) => `- ${x}`), ""] : [])
  const section = (title: string, xs: string[]) => (xs.length ? [title, ...xs, ""] : [])
  const rayons = [...new Set(courses.map((c) => c.rayon))]
  const out = [
    `Menu ${m.semaine} : ${m.plats.length} plats, ${total} portions, budget ${num(m.params.budget)} €${budgetNote}`,
    "",
    ...list("ERREURS", uniqErrors.map(enClair)),
    ...list("ALERTES", uniqWarnings.map(enClair)),
    ...section(
      "PLANNING",
      planning.map((p) => `${dayName(p.jour)} : ${p.repas.map((r) => `${r.moment ? r.moment + " " : ""}${r.plat} (${r.congele ? "congélo" : "frigo"})`).join(" · ")}`),
    ),
    ...section("CONGÉLATEUR", freeze.map((x) => `- ${x}`)),
    ...section(
      "RÉPARTITION (à réserver avant de cuisiner)",
      repartition.map((r) => {
        const parts = r.parts.map((p) => `${p.recette} ${p.quantite}${p.plats.length ? ` [${p.plats.map((x) => `${x.plat} ${x.quantite}`).join(", ")}]` : ""}`)
        return `- ${r.nom} : ${r.total} → ${[...parts, ...(r.reste ? [`reste ${r.reste}`] : [])].join(" · ")}`
      }),
    ),
    `COURSES : ${num(paid)} € / ${num(m.params.budget)} €`,
    ...rayons.flatMap((rayon) => [rayon, ...courses.filter((c) => c.rayon === rayon).map((c) => `  - ${c.nom} : besoin ${c.besoin} → acheter ${c.achat} · ${num(c.cout)} €`)]),
    "",
    ...(placard.length ? [`PLACARD (vérifier) : ${placard.map((x) => `${x.nom} (${x.quantite})`).join(", ")}`, ""] : []),
    ...(nutrition.length
      ? [
          "NUTRITION (par portion)",
          ...nutrition.map((x) => `- ${x.plat} : ${nutritionLine(x.portion)}`),
          "",
          "NUTRITION PAR JOUR (par personne)",
          ...nutrition_jour.map((x) => `${dayName(x.jour)} : ${nutritionLine(x.total)}`),
          "",
        ]
      : []),
    "COÛT CONSOMMÉ",
    ...couts.map((c) => `- ${c.plat} : ${num(c.total)} € (${num(c.portion)} €/portion)`),
    "",
    `SESSION : ${minutes} / ${d.foyer.session_max_min} min`,
  ].join("\n")
  const report: Report = { courses, placard, restes, repartition, planning, congelateur: freeze, nutrition, nutrition_jour, couts, session_min: minutes, ingredients_etapes }
  return { errors: uniqErrors, warnings: uniqWarnings, out, paid, ...report }
}

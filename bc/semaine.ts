import { allergiesDuFoyer } from "./allergies.ts"
import { debutDuPlan, mondayOf } from "./calendrier.ts"
import { menuCo2, niveauCo2 } from "./co2.ts"
import { DAY, round2 } from "./commun.ts"
import { boites } from "./conservation.ts"
import { controles, dureeBatch } from "./controles.ts"
import { manquant, suffit } from "./courses.ts"
import { peremptionCourte } from "./peremption.ts"
import type { Cuissons } from "./peremption.ts"
import type { Choix } from "./planning.ts"
import { EQUIPEMENTS } from "./referentiel.ts"
import type { Equipement } from "./referentiel.ts"
import { allergique } from "./regimes.ts"
import { horsSaison, moisSaison } from "./saisons.ts"
import type { Pays } from "./saisons.ts"
import type { Langue } from "./messages.ts"
import { vue } from "./problemes.ts"
import type { Probleme } from "./problemes.ts"
import type { RecetteLue } from "./allergenes-texte.ts"
import type { Catalog, Menu, Moment, Personne, Reference, Result } from "./types.ts"

export type Couverts = { servis: number; total: number; manquants: { jour: number; moment: Moment; noms: string[] }[] }
type Donnees = { catalog: Catalog; reference: Reference; co2: Record<string, number> }
type ReglagesApercu = { session_max_min: number; congelateur: number | null; equipement: Equipement[]; pays: Pays | null }

export const bloquantes = (errors: Probleme[]) => errors.filter((e) => e.bloquante)
// les erreurs bloquantes d'un plan changé qui n'étaient pas déjà dans l'ancien
export const nouvellesBloquantes = (avant: Probleme[], apres: Probleme[]) => {
  const deja = new Set(bloquantes(avant).map((e) => e.texte))
  return bloquantes(apres).filter((e) => !deja.has(e.texte)).map((e) => e.textes)
}

// les repas à servir de debut au jour 7, et ceux où quelqu'un reste sans plat
export function couverts(plan: Pick<Menu, "non_couverts"> | null, total: number, convives: { id: string; nom: string }[]): Couverts {
  const noms = new Map(convives.map((p) => [p.id, p.nom]))
  const manquants = (plan?.non_couverts ?? []).map(({ jour, moment, mangeurs }) => ({ jour, moment, noms: mangeurs.map((x) => noms.get(x) ?? x) }))
  return { servis: total - manquants.length, total, manquants }
}

// le plan validé garde son jour 1 même si le jour de session change ; un ancien plan commence lundi, une semaine sans plan suit le réglage
export const departDuPlan = (menu: Pick<Menu, "depart"> | null, reglage: number) => (menu ? (menu.depart ?? 1) : reglage)

// la date AAAA-MM-JJ du jour 1 du plan, pour nommer les jours
// apres : le nombre de jours à passer
export const jourUn = (semaine: string, depart: number, apres = 0) => new Date(debutDuPlan(semaine, depart).getTime() + apres * DAY).toISOString().slice(0, 10)

// le mois de saison de la semaine dans le pays du foyer (hémisphère sud décalé), null sous les tropiques
export const moisDeLaSemaine = (semaine: string, pays: Pays | null) => moisSaison(mondayOf(semaine).getUTCMonth() + 1, pays)

// le foyer a changé (personnes, repas, régimes, jour de session…) depuis le dernier plan ; un plan d'avant le lot 3 n'en sait rien
export const foyerChange = (menu: Pick<Menu, "signature"> | null, signature: string) => !!menu?.signature && menu.signature !== signature

// Le coût affiché et le contrôle du budget suivent les dépenses réelles du foyer ; le menu garde son estime brute.
export function apercuSemaine(o: {
  semaine: string
  plan: Menu
  verifie: Result
  facteur: number
  choix: (RecetteLue & Pick<Choix, "id" | "nom">)[]
  couverts: Couverts
  budget: number
  depart: number
  reglages: ReglagesApercu
  personnes: Personne[]
  data: Donnees
  langue?: Langue
}) {
  const langue = o.langue ?? "fr"
  const apercu = { ...o.verifie, paid: round2(o.verifie.paid * o.facteur) }
  const co2 = menuCo2(o.plan, o.data)
  return {
    cout: apercu.paid,
    // recettes bout à bout (anciennes versions de l'app) ; duree_batch estime la session organisée
    session_min: apercu.session_min,
    duree_batch: dureeBatch(apercu.session_min),
    articles: apercu.courses.length,
    // seulement ce que l'utilisateur doit corriger avant de valider ; le budget se lit déjà dans le coût
    erreurs: bloquantes(apercu.errors).map((e) => vue(e, langue)),
    // les soirs de cuisson mal choisis : à lire, jamais bloquant
    alertes: apercu.warnings.filter((e) => e.code === "soir").map((e) => vue(e, langue)),
    // les allergies du foyer face aux plats choisis : les plats à retirer se montrent avant tout le reste
    allergies: allergiesDuFoyer(o.choix, o.personnes, o.data.catalog, langue),
    // les articles emballés dont l'étiquette est à lire en magasin
    etiquettes: [...apercu.courses, ...apercu.placard].filter((x) => x.verifier.length).length,
    couverts: o.couverts,
    depart: o.depart,
    debut_plan: jourUn(o.semaine, o.depart),
    planning: apercu.planning,
    // par portion servie, face aux repas types ; et les fruits et légumes pas de saison le mois de la semaine
    co2_portion: round2(co2),
    co2_niveau: niveauCo2(co2, o.data.reference.co2),
    hors_saison: horsSaison([...new Set(o.choix.flatMap((r) => r.ingredients.map((l) => l.nom)))], o.data.catalog, moisDeLaSemaine(o.semaine, o.reglages.pays)),
    controles: controles({
      menu: o.plan,
      r: apercu,
      couverts: o.couverts,
      budget: o.budget,
      duree_max: o.reglages.session_max_min,
      congelateur: o.reglages.congelateur,
      materiel: o.reglages.equipement.map((e) => EQUIPEMENTS[e].libelle.toLowerCase()),
      textes: o.choix.flatMap((r) => (r.etapes ?? []).map((e) => e.texte)),
      catalogue: o.data.catalog,
      sel_max: o.data.reference.nutrition.sel_max,
      allergique: allergique(o.personnes),
    }, langue),
  }
}

type Rapport = Pick<Result, "paid" | "courses" | "placard">
type Case = { nom: string; achat: string | null; par: string | null; coche: boolean; acheter: boolean; peremption: string | null }

// les lignes du placard que le foyer a choisi d'acheter
const aAcheter = (cases: Case[]) => new Set(cases.filter((x) => x.acheter).map((x) => x.nom))

export const placardAchete = (rapport: Rapport, cases: Case[]) => {
  const acheter = aAcheter(cases)
  return rapport.placard.map((x) => ({ ...x, acheter: acheter.has(x.nom) }))
}

// la liste et les lignes du placard à acheter
export const totalCourses = (rapport: Rapport, cases: Case[]) => {
  const acheter = aAcheter(cases)
  return round2(rapport.paid + rapport.placard.reduce((s, x) => s + (acheter.has(x.nom) ? x.cout : 0), 0))
}

const lignesDu = (rapport: Rapport | null) => new Map((rapport ? [...rapport.courses, ...rapport.placard] : []).map((x) => [x.nom, x]))

// ce qu'il faut racheter d'un article déjà acheté en partie, et ce que cela coûte
function aRacheter(x: Case, ligne: { achat: string; cout: number } | undefined) {
  if (!ligne) return {}
  const m = manquant(x.achat ?? "", ligne.achat)
  return m ? { manque: m.texte, manque_cout: round2(m.part * ligne.cout) } : {}
}

const couvre = (achete: string, voulu: string | undefined) => achete === voulu || (!!voulu && suffit(achete, voulu))
// a_jour faux : il faut en acheter plus que ce qui a été coché (revalidation), la case ne vaut plus ; moins, ou si plus aucun plat à cuisiner n'en demande (finis), l'article est déjà acheté ; peremption_courte : la date lue tombe avant le jour que l'achat de ces courses doit atteindre (limiteDe)
export function casesCochees(cases: Case[], rapport: Rapport | null, cuissons: Map<string, Cuissons> = new Map(), courses: string | null = null, finis: Set<string> = new Set()) {
  const lignes = lignesDu(rapport)
  const aJour = (x: Case) => {
    const achat = lignes.get(x.nom)?.achat
    return x.achat === null || finis.has(x.nom) || couvre(x.achat, achat)
  }
  return cases.filter((x) => x.coche).map((x) => ({ nom: x.nom, achat: x.achat, par: x.par, acheter: x.acheter, a_jour: aJour(x), ...(aJour(x) ? {} : aRacheter(x, lignes.get(x.nom))), ...peremptionDe(x.peremption, cuissons.get(x.nom), courses) }))
}

export const peremptionDe = (peremption: string | null, c: Cuissons | undefined, courses: string | null = null) => ({ peremption, peremption_courte: !!peremption && peremptionCourte(peremption, c, courses) })

// ce qu'on écrit sur chaque boîte en fin de session
export const etiquettesBoites = (menu: Menu, catalog: Catalog) => boites(menu, catalog).plats.map(({ plat, nom, frigo, limite, congelateur }) => ({ plat, nom, frigo, limite, congelateur }))

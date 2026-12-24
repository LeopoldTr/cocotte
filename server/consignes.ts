import { mondayOf } from "../bc/calendrier.ts"
import type { Langue } from "../bc/messages.ts"
import { enClairDans } from "../bc/problemes.ts"
import { ALLERGENE_NOM, correspondances } from "../bc/regimes.ts"
import { ALLERGENES } from "../bc/types.ts"
import type { Catalog, Mangeur, Personne, Result } from "../bc/types.ts"
import { appareil, type Equipement } from "../bc/referentiel.ts"
import type { Reglages } from "./schemas.ts"

// Les consignes d'écriture des recettes et le brief du foyer que l'assistant reçoit par le MCP ; la validation reste dans redaction.ts.

const LIGNES = [
  "Tu proposes des recettes de batch cooking pour un foyer en France : tout est cuisiné en une seule session, puis mangé au fil de la semaine.",
  "Réponds en français. nom : nom appétissant et court, le plat seul, qui suffit à le reconnaître. description : une courte phrase qui dit ce qui l'accompagne ou le distingue, sans répéter le nom. cuisine : une des cuisines autorisées, écrite exactement comme dans la liste.",
  "portions : nombre de portions pour lesquelles les quantités sont écrites (4 de préférence) ; l'application les met à l'échelle.",
  "ingredients : liste exhaustive, sel et huile compris, quantités réalistes. unite : g ou ml de préférence, piece pour ce qui se compte (œuf, citron), cs (15 ml) ou cc (5 ml) pour ce qui se mesure à la cuillère : épices, sel, sucre, condiments, huile et sauces jusqu'à 4 cs (« 2 cs d'huile d'olive », « 1 cc de sel », pas « 30 ml » ni « 5 g »).",
  "Utilise les noms du catalogue fourni chaque fois que l'ingrédient y figure, à l'identique ; n'ajoute un autre ingrédient que s'il est indispensable.",
  "etapes : la session de cuisine, suivie à la lettre par quelqu'un qui n'a jamais fait la recette. Une étape = un geste ou un poste (découper, saisir, mijoter…), avec sa durée en minutes : 15 minutes de travail actif au plus, mais une cuisson sans surveillance (four, mijotage) reste une seule étape avec sa durée totale, et la termine : ce qui se fait à la sortie du four ou du feu commence l'étape suivante (l'application lance un minuteur et propose une autre recette pendant ce temps).",
  "Chaque étape dit tout ce qu'il faut pour la faire sans relire la liste : quantités, taille de découpe (dés de 2 cm, lamelles de 5 mm), ustensile et sa taille, intensité du feu ou température du four, durée, et le signe que c'est prêt (doré, fondant à la pointe du couteau, sauce nappante). Une quantité du texte garde l'unité de la liste (« 1 cc de sel », pas « 5 g de sel »).",
  "Donne les proportions d'eau ou de liquide pour toute cuisson (riz, céréales, légumineuses), le nombre et le poids des pièces à façonner (boulettes, galettes), et à quoi faire attention (ne pas remuer, couvrir, saler en fin de cuisson).",
  "Pas d'étape de réchauffage : elle va dans jour_j, détaillée de la même façon (temps et puissance au micro-ondes ou au four).",
  "Chaque recette est autonome : ses étapes ne parlent que d'elle, sans renvoyer aux autres recettes ni organiser la session ; c'est l'application qui enchaîne les recettes.",
  "frigo_jours : jours de conservation au frigo (0 à 4). congelable : le plat supporte-t-il la congélation. jour_j : ce qu'il reste à faire le jour du repas (réchauffer, assaisonner, cuire des pâtes…), vide si rien.",
  "rangement : comment conserver le plat (contenant, séparer la sauce…). froid : le plat se mange froid sans réchauffer (salade, taboulé, wrap…).",
  "Respecte strictement les contraintes du foyer : une allergie vaut pour toute la session, sans aucune trace dans aucune recette.",
  "Chacun mange les plats compatibles avec son régime, son sans porc et ses « ne mange pas », aux repas indiqués : une recette peut ne pas convenir à quelqu'un, jamais à personne. Propose assez de plats compatibles avec chaque personne pour tous ses repas (au moins un plat végétarien si quelqu'un l'est, etc.), et des plats froids pour qui emporte son repas sans micro-ondes.",
  "Propose surtout de vrais plats cuisinés qui gagnent à être faits en grande quantité : plats au four (gratin, lasagnes, enchiladas, tourte, feuilleté), mijotés, currys, chilis, plats en sauce. Peu de travail actif, une longue cuisson sans surveillance, et meilleurs réchauffés.",
  "Pas plus d'un assemblage (salade composée, bol de céréales, crudités) par semaine, et seulement si des repas doivent se manger froids.",
  "Évite les aliments à éviter ; tiens compte des goûts et des notes des membres : une recette notée top dit le genre de plat que le foyer veut retrouver (même type de plat, autres saveurs), une recette notée bof le genre à éviter.",
  "Ne repropose ni les recettes déjà proposées cette semaine ni celles des semaines récentes ; varie les cuisines, les protéines et les textures entre les recettes.",
  "Le coût total des courses doit tenir dans le budget de la semaine, et la session entière dans la durée maximale indiquée.",
]
export const SYSTEM = LIGNES.join("\n")

export type Contexte = {
  nombre: number
  semaine: string
  saison: { dans: string | null; produits: string[] }
  consigne: string
  ecartees: { nom: string; raison: string }[]
  restes: string[]
  repas: number
  portions: number
  budget: number
  reglages: object
  equipement: Equipement[]
  lieu_courses: Reglages["lieu_courses"]
  contraintes: string[]
  besoins: string[]
  membres: object[]
  deja_proposees: string[]
  recentes: string[]
  recettes_du_foyer: object[]
  catalogue: string[]
}

const jour = new Intl.DateTimeFormat("fr-FR", { weekday: "long", day: "numeric", month: "long", year: "numeric", timeZone: "UTC" })
const mois = new Intl.DateTimeFormat("fr-FR", { month: "long", timeZone: "UTC" })

const COURSES: Record<NonNullable<Reglages["lieu_courses"]>, string> = {
  marche: "Courses au marché : privilégie les produits de saison achetés en vrac (légumes, fruits, viande, fromage à la coupe), pas de produits exotiques ou emballés introuvables au marché.",
  supermarche: "Courses au supermarché : les produits emballés courants conviennent.",
  drive: "Courses au drive : les produits emballés courants conviennent, pas de produit à la coupe.",
  mixte: "Courses au marché et au supermarché : des produits de saison en vrac comme des produits emballés courants.",
}

// les plaques de cuisson vont de soi ; une liste vide n'a pas été remplie : on ne compte alors que sur le four en plus
const equipementPrompt = (e: Equipement[]) =>
  e.length
    ? `Équipement du foyer : plaques de cuisson, ${e.map(appareil).join(", ")}. N'utilise aucun autre appareil. C'est ce que le foyer possède, pas une liste à employer : chaque cuisson prend la méthode qui donne le meilleur goût et la meilleure texture (rôtir au four, saisir, mijoter, vapeur), même si elle est plus longue.${e.includes("micro_ondes") ? " Le micro-ondes ne cuit rien pendant la session : il sert à réchauffer au jour J." : ""}`
    : "Équipement du foyer non précisé : plaques de cuisson et four seulement, aucun autre appareil."

// hors de la France métropolitaine, l'assistant connaît mieux les produits du lieu qu'une liste
const saisonPrompt = (m: string, s: Contexte["saison"]) =>
  s.produits.length ? `de saison en ${m}${s.dans ? ` ${s.dans}` : ""} : ${s.produits.join(", ")}` : `le foyer vit ${s.dans} : privilégie les produits de saison là-bas en ${m}`

const listeTiree = (titre: string, lignes: string[]) => (lignes.length ? [titre, ...lignes.map((x) => `- ${x}`)] : [])

const demandesPrompt = (c: Contexte) => [
  ...(c.consigne ? [`Demande du foyer pour cette semaine, prioritaire sur le reste : ${c.consigne}`] : []),
  ...listeTiree("Idées écartées par le foyer cette semaine, à ne pas reproposer :", c.ecartees.map((e) => `${e.nom}${e.raison ? ` : ${e.raison}` : ""}`)),
  ...listeTiree("Restes de la semaine précédente, à utiliser si ça s'y prête :", c.restes),
]

const donneesPrompt = (c: Contexte) => [
  `Membres et préférences : ${JSON.stringify(c.membres)}`,
  `Déjà proposées cette semaine : ${JSON.stringify(c.deja_proposees)}`,
  `Mangées les semaines récentes : ${JSON.stringify(c.recentes)}`,
  `Recettes connues du foyer et leurs notes : ${JSON.stringify(c.recettes_du_foyer)}`,
  `Catalogue d'ingrédients : ${c.catalogue.join(", ")}`,
]

export const userPrompt = (c: Contexte) =>
  [
    `Propose ${c.nombre} recettes pour ${c.repas} repas (${c.portions} portions au total), budget ${c.budget} €.`,
    `Semaine du ${jour.format(mondayOf(c.semaine))} ; ${saisonPrompt(mois.format(mondayOf(c.semaine)), c.saison)}`,
    "Empreinte carbone : à budget égal, préfère les légumineuses, les œufs, la volaille et les poissons gras aux viandes rouges, et les produits de saison aux produits de serre ou importés.",
    ...demandesPrompt(c),
    `Réglages du foyer : ${JSON.stringify(c.reglages)}`,
    equipementPrompt(c.equipement),
    ...(c.lieu_courses ? [COURSES[c.lieu_courses]] : []),
    ...listeTiree("Contraintes à respecter strictement :", c.contraintes),
    ...c.besoins,
    ...donneesPrompt(c),
  ].join("\n")

const REGIME: Partial<Record<Personne["regime"], string>> = {
  pescetarien: "pescétarien : pas de viande, ni bouillon ou fond de viande",
  vegetarien: "végétarien : ni viande ni poisson, ni bouillon, fond ou sauce qui en contient",
  vegetalien: "vegan : rien d'origine animale (viande, poisson, lait, beurre, crème, fromage, œufs, miel)",
}

const RELIRE = "Le contrôle des allergies aide, mais ne voit pas tout : relis chaque texte de tes recettes, et dis au foyer de toujours lire la recette et l'étiquette des produits."

// Les contraintes dures en clair : les allergies pour toute la session, puis le régime, le sans porc et les « ne mange pas » de chacun, avec les articles du catalogue qu'ils attrapent.
export function contraintes(personnes: Personne[], cat: Catalog): string[] {
  const allergies = ALLERGENES.flatMap((a) => {
    const qui = personnes.filter((p) => p.allergenes.includes(a)).map((p) => p.nom)
    return qui.length ? [`${ALLERGENE_NOM[a]} (${qui.join(", ")})`] : []
  })
  return [
    ...(allergies.length ? [`Allergies, aucune trace, pour toute la session : ${allergies.join(", ")}`, RELIRE] : []),
    ...personnes.flatMap((p) => {
      const c = [
        ...(REGIME[p.regime] ? [REGIME[p.regime]] : []),
        ...(p.sans_porc ? ["sans porc"] : []),
        ...p.exclus.map((t) => `ne mange pas ${t} (${correspondances(t, cat).join(", ") || "aucun article du catalogue, à respecter quand même"})`),
      ]
      return c.length ? [`${p.nom} : ${c.join(" ; ")}`] : []
    }),
  ]
}

const JOURS = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
const NOM_REGIME: Partial<Record<Personne["regime"], string>> = { pescetarien: "pescétarien", vegetarien: "végétarien", vegetalien: "vegan" }
const quand = (js: number[]) => (js.length === 7 ? "tous les jours" : js.join() === "0,1,2,3,4" ? "du lundi au vendredi" : js.map((j) => JOURS[j]).join(", "))

type CasesMangeur = { i: number; r: Mangeur["repas"][number] }[]

const momentDesCases = (cs: CasesMangeur, m: number) => cs.flatMap((c) => (c.i % 2 === m ? [Math.floor(c.i / 2)] : []))
const quandRepas = (midi: number[], soir: number[]) =>
  midi.join() === soir.join() ? `midi et soir ${quand(midi)}` : [midi.length ? `midi ${quand(midi)}` : "", soir.length ? `soir ${quand(soir)}` : ""].filter(Boolean).join(" ; ")
const detailsMangeur = (p: Mangeur): string[] => [...(NOM_REGIME[p.regime] ? [NOM_REGIME[p.regime] as string] : []), ...(p.part < 1 ? ["demi-portion"] : [])]

const emporterPrompt = (p: Mangeur, n: number) => (n ? ` (${n} à emporter${p.micro_ondes ? "" : " sans micro-ondes"})` : "")
const entreParentheses = (details: string[]) => (details.length ? ` (${details.join(", ")})` : "")

const ligneMangeur = (p: Mangeur, cs: CasesMangeur, n: number) => {
  const [midi, soir] = [momentDesCases(cs, 0), momentDesCases(cs, 1)]
  if (!midi.length && !soir.length) return []
  return [`- ${p.nom}${entreParentheses(detailsMangeur(p))} : ${quandRepas(midi, soir)}${emporterPrompt(p, n)}`]
}

// Les repas à couvrir à partir du créneau debut, dont ceux à emporter, puis qui mange quand
export function besoinsPrompt(personnes: Mangeur[], debut: number, depart = 1): string[] {
  // i reste la case de la semaine type (0 = lundi midi) ; le créneau du plan la décale du jour 1
  const cases = (p: Mangeur): CasesMangeur => p.repas.flatMap((r, i) => ((i - (depart - 1) * 2 + 14) % 14 >= debut && r ? [{ i, r }] : []))
  const creneaux = new Set(personnes.flatMap((p) => cases(p).map((c) => c.i))).size
  const emporter = (p: Mangeur) => cases(p).filter((c) => c.r === "emporter").length
  const froids = personnes.filter((p) => !p.micro_ondes && emporter(p))
  const nEmporter = personnes.reduce((s, p) => s + emporter(p), 0)
  const nFroids = froids.reduce((s, p) => s + emporter(p), 0)
  return [
    `Repas à couvrir : ${creneaux}${nEmporter ? `, dont ${nEmporter} à emporter` : ""}${nFroids ? `, dont ${nFroids} sans micro-ondes (${froids.map((p) => p.nom).join(", ")}) : il faut des plats qui se mangent froids` : ""}`,
    "Qui mange quand :",
    ...personnes.flatMap((p) => ligneMangeur(p, cases(p), emporter(p))),
  ]
}

// Seules les erreurs franches sont signalées à l'assistant. Avec les alertes de nutrition, de restes et de conservation, il dénaturait ses recettes pour
// passer le contrôle (banc : fidélité à la cuisine 98 → 65 %, duel recettes perdu 1 à 13). La durée totale de session non plus : les étapes
// sont enchaînées recette par recette, la somme dépasse toujours et il tricherait sur les minutes. Un repas sans plat, si : la semaine ne serait pas préremplie.
export function retours(r: Pick<Result, "errors" | "warnings" | "courses">, langue: Langue = "fr"): string[] {
  const chers = [...r.courses]
    .sort((a, b) => b.cout - a.cout)
    .slice(0, 5)
    .map((c) => (langue === "fr" ? `${c.nom} ${c.cout.toFixed(2).replace(".", ",")} €` : `${c.nom} €${c.cout.toFixed(2)}`))
    .join(", ")
  return [
    ...r.errors
      .filter((e) => !(e.code === "session" && /^[\d.,]+ min/.test(e.texte)) && e.code !== "conservation")
      .map((e) => (e.code === "budget" ? `${enClairDans(e, langue)} ; ${langue === "fr" ? "postes les plus chers :" : "most expensive items:"} ${chers}` : enClairDans(e, langue))),
    ...r.warnings.filter((w) => ["à éviter", "structure", "session", "repas"].includes(w.code)).map((w) => enClairDans(w, langue)),
  ]
}

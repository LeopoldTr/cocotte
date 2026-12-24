import { num, short } from "../commun.ts"
import { point, quantiteEn, t } from "../messages.ts"
import type { Texte } from "../messages.ts"

const eur = (n: number) => t(`${num(n)} €`, `€${point(num(n))}`)
const s = (n: number) => (n >= 2 ? "s" : "")

// Les problèmes du contrôle d'un menu (bc/check.ts), un identifiant par message ; les fragments déjà traduits (jour, motif) arrivent en Texte.
export const msgCheck = {
  ingredientInconnu: (nom: string, recette: string) => t(`ingrédient inconnu : "${nom}" (${recette})`, `unknown ingredient: "${nom}" (${recette})`),
  uniteIncompatible: (unite: string, cle: string, recette: string) => t(`unité "${unite}" incompatible pour ${cle} (${recette})`, `unit "${unite}" is not compatible with ${cle} (${recette})`),
  allergene: (motif: Texte, article: string, recette: string, qui: string) => t(`${motif.fr} : ${article} (${recette}) — ${qui}`, `${motif.en}: ${article} (${recette}) — ${qui}`),
  // corriger, ce n'est pas effacer le mot : l'aliment resterait dans le plat sans que rien ne le dise
  allergeneEcrit: (motif: Texte, mention: Texte, recette: string, qui: string) =>
    t(
      `${motif.fr} : ${mention.fr} (${recette}) — ${qui}. Écarte cette recette, ou corrige-la : retire l'aliment, pas seulement le mot ; si c'est autre chose, écris son nom complet`,
      `${motif.en}: ${mention.en} (${recette}) — ${qui}. Leave this recipe out, or fix it: remove the food, not just the word; if it is something else, write its full name`,
    ),
  // la recette dit « sans … », mais une autre phrase empêche de le croire : c'est elle qu'il faut montrer
  allergeneNie: (motif: Texte, mention: Texte, annule: Texte[], recette: string, qui: string) =>
    t(
      `${motif.fr} : ${mention.fr} (${recette}) — ${qui}. La recette dit « sans », mais ce n'est pas cru à cause de ${annule.map((x) => x.fr).join(" et de ")}. Si personne n'a cet aliment dans son assiette, enlève ou reformule ${annule.length > 1 ? "ces phrases" : "cette phrase"} ; sinon, écarte cette recette`,
      `${motif.en}: ${mention.en} (${recette}) — ${qui}. The recipe says “without”, but that is not trusted because of ${annule.map((x) => x.en).join(" and ")}. If nobody has this food on their plate, remove or reword ${annule.length > 1 ? "these sentences" : "this sentence"}; otherwise, leave this recipe out`,
    ),
  exclu: (recette: string, article: string, qui: string, motif: Texte) => t(`${recette} : ${article} — ${qui} ${motif.fr}`, `${recette}: ${article} — ${qui} ${motif.en}`),
  aEviter: (recette: string, article: string, qui: string, motif: Texte) => t(`${recette} : ${article} — ${qui} ${motif.fr}`, `${recette}: ${article} — ${qui} ${motif.en}`),
  etiquette: (motif: Texte, article: string, recette: string) => t(`${motif.fr} : ${article} (${recette}) — vérifier l'étiquette`, `${motif.en}: ${article} (${recette}) — check the label`),
  portionsNulles: (nom: string, portions: number) => t(`${nom} : ${portions} portions`, `${nom}: ${portions} portions`),
  viandeCoupee: (nom: string, animale: number, min: number) =>
    t(
      `${nom} : viande ou poisson ${num(animale)} portion/pers coupée de légumineuses (min ${num(min, 2)}, ou sans viande)`,
      `${nom}: meat or fish ${point(num(animale))} portion/person cut with legumes (min ${point(num(min, 2))}, or go meatless)`,
    ),
  groupeHorsBornes: (nom: string, groupe: string, u: number, borne: "min" | "max", valeur: number) =>
    t(`${nom} : ${groupe} ${num(u)} portion/pers (${borne} ${num(valeur, 1)})`, `${nom}: ${groupe} ${point(num(u))} portion/person (${borne} ${point(num(valeur, 1))})`),
  groupeAbsent: (nom: string, groupe: string) => t(`${nom} : pas de ${groupe}`, `${nom}: no ${groupe}`),
  totalPortions: (total: number, voulu: number) => t(`${total} portions au lieu de ${voulu}`, `${total} portions instead of ${voulu}`),
  totalPlats: (total: number, voulu: number) => t(`${total} plats au lieu de ${voulu}`, `${total} dishes instead of ${voulu}`),
  cuisineDouble: (cuisine: string) => t(`cuisine en double : ${cuisine}`, `duplicate cuisine: ${cuisine}`),
  cuisineHorsRotation: (cuisine: string, plat: string) => t(`cuisine hors rotation : ${cuisine} (${plat})`, `cuisine outside the rotation: ${cuisine} (${plat})`),
  joursManquants: (plat: string) => t(`${plat} : jours manquants`, `${plat}: days missing`),
  platImposeAbsent: (terme: string) => t(`plat imposé absent : ${terme}`, `required dish missing: ${terme}`),
  idEnDouble: (id: string) => t(`id en double : ${id}`, `duplicate id: ${id}`),
  repartitionVers: (prep: string, id: string) => t(`${prep} : répartition vers "${id}", qui n'est pas un plat`, `${prep}: split towards "${id}", which is not a dish`),
  repartitionTrop: (prep: string, somme: number) => t(`${prep} : répartition ${num(somme)} (> 1)`, `${prep}: split ${point(num(somme))} (> 1)`),
  repartitionReste: (prep: string, somme: number) => t(`${prep} : répartition ${num(somme)} (< 1, il en restera)`, `${prep}: split ${point(num(somme))} (< 1, some will be left)`),
  dejaFait: (plat: string, semaine: string) => t(`${plat} : déjà fait en ${semaine}`, `${plat}: already made in ${semaine}`),
  frigoJours: (plat: string, jours: number, max: number) => t(`${plat} : frigo_jours ${jours} > ${max} pour un plat cuisiné`, `${plat}: frigo_jours ${jours} > ${max} for a cooked dish`),
  serviTropTard: (plat: string, jour: Texte, garde: number) =>
    t(`${plat} : servi ${jour.fr} mais ne tient que ${garde} j et ne se congèle pas`, `${plat}: served ${jour.en} but keeps only ${garde} d and can't be frozen`),
  soirSansDiner: (plat: string, jour: Texte) =>
    t(`${plat} : cuisinée ${jour.fr} soir, mais personne ne dîne à la maison ce soir-là`, `${plat}: cooked on ${jour.en} evening, but nobody has dinner at home that evening`),
  soirPasse: (plat: string, jour: Texte, premier: Texte, moment: Texte) =>
    t(`${plat} : cuisinée ${jour.fr} soir, déjà passé : la semaine ne sert qu'à partir de ${premier.fr} ${moment.fr}`, `${plat}: cooked on ${jour.en} evening, already past: the week is only served from ${premier.en} ${moment.en}`),
  // garde : la fin vient de sa conservation (plat non congelable), pas de la fin de la semaine
  soirTropPeuDeRepas: (plat: string, jour: Texte, portions: number, repas: number, fin: Texte, garde: boolean) =>
    t(
      `${plat} : ${short(portions)} portions cuisinées ${jour.fr} soir, mais seulement ${short(repas)} à servir d'ici ${fin.fr} soir${garde ? ", après quoi elle ne se garde plus" : ""}`,
      `${plat}: ${point(short(portions))} portions cooked on ${jour.en} evening, but only ${point(short(repas))} can be served by ${fin.en} evening${garde ? ", after which it no longer keeps" : ""}`,
    ),
  serviAvantCuisson: (plat: string, jour: Texte, cuisson: Texte) =>
    t(`${plat} : servi ${jour.fr} mais cuisiné ${cuisson.fr} soir`, `${plat}: served ${jour.en} but cooked ${cuisson.en} evening`),
  prepTropTard: (prep: string, plat: string, jour: Texte, garde: number) =>
    t(`${prep} : portion ${plat} servie ${jour.fr} mais ne tient que ${garde} j`, `${prep}: share for ${plat} served ${jour.en} but keeps only ${garde} ${garde > 1 ? "days" : "day"}`),
  portionsDeTrop: (plat: string, trop: number) => t(`${plat} : ${short(trop)} portion${s(trop)} de trop`, `${plat}: ${point(short(trop))} extra portion${s(trop)}`),
  rienPour: (quand: Texte, sans: Texte) => t(`${quand.fr} : rien pour ${sans.fr}`, `${quand.en}: nothing for ${sans.en}`),
  rienDePrevu: (quand: Texte, noms: string) => t(`${quand.fr} : rien de prévu pour ${noms}`, `${quand.en}: nothing planned for ${noms}`),
  dureeSession: (minutes: number, max: number) => t(`${minutes} min > ${max} min`, `${minutes} min > ${max} min`),
  etapeRecetteInconnue: (extrait: string, id: string) => t(`étape "${extrait}" : recette inconnue "${id}"`, `step "${extrait}": unknown recipe "${id}"`),
  mentionAbsente: (etape: number, recettes: string, cle: string) =>
    t(`étape ${etape} (${recettes}) mentionne ${cle}, absent des recettes de l'étape`, `step ${etape} (${recettes}) mentions ${cle}, which isn't in the step's recipes`),
  recetteSansEtape: (nom: string) => t(`${nom} n'apparaît dans aucune étape`, `${nom} doesn't appear in any step`),
  reste: (nom: string, enTrop: string, cout: number, pack: string) => t(`${nom} : ${enTrop} en trop (${num(cout)} €), vendu par ${pack}`, `${nom}: ${quantiteEn(enTrop)} extra (€${point(num(cout))}), sold in ${quantiteEn(pack)}`),
  budget: (paye: number, max: number) => t(`${eur(paye).fr} > ${eur(max).fr}`, `${eur(paye).en} > ${eur(max).en}`),
  sansCiqual: (cle: string, plat: string) => t(`${cle} : pas de code CIQUAL connu (${plat})`, `${cle}: no known CIQUAL code (${plat})`),
  personneNePeut: (nom: string, qui: Texte) => t(`${nom} : personne ne peut la manger — ${qui.fr}`, `${nom}: nobody can eat it — ${qui.en}`),
  // la constitution du catalogue (server/partage.ts)
  horsRegime: (regime: string) => t(`la recette n'est pas ${regime}`, `the recipe is not ${regime}`),
  memePlat: (nom: string, distance: number) => t(`même plat que « ${nom} » (distance ${distance.toFixed(2)})`, `same dish as "${nom}" (distance ${distance.toFixed(2)})`),
  // catalogue (bc/catalogue.ts)
  uniteInvalide: (nom: string, unite: string) => t(`${nom} : unité "${unite}" invalide`, `${nom}: invalid unit "${unite}"`),
  prixInvalide: (nom: string) => t(`${nom} : prix invalide`, `${nom}: invalid price`),
  categorieInconnue: (nom: string, cat: string) => t(`${nom} : catégorie "${cat}" inconnue`, `${nom}: unknown category "${cat}"`),
  rayonInconnu: (nom: string, rayon: string) => t(`${nom} : rayon "${rayon}" inconnu`, `${nom}: unknown aisle "${rayon}"`),
  champInvalide: (nom: string, champ: string) => t(`${nom} : ${champ} invalide`, `${nom}: invalid ${champ}`),
  poidsPieceManquant: (nom: string) => t(`${nom} : poids_piece manquant`, `${nom}: poids_piece missing`),
}

// Les repères nutritionnels d'une portion (bc/nutrition.ts) : « {plat} : {ce qui dépasse} par portion »
export const nutrition = {
  parPortion: (plat: string, quoi: Texte) => t(`${plat} : ${quoi.fr} par portion`, `${plat}: ${quoi.en} per portion`),
  kcal: (v: number, min: number, max: number) => t(`${Math.round(v)} kcal (${min}-${max})`, `${Math.round(v)} kcal (${min}-${max})`),
  proteines: (v: number, min: number) => t(`protéines ${num(v, 1)} g (min ${min})`, `protein ${point(num(v, 1))} g (min ${min})`),
  lipides: (v: number, max: number) => t(`lipides ${num(v, 1)} g (max ${max})`, `fat ${point(num(v, 1))} g (max ${max})`),
  ags: (v: number, max: number) => t(`AG saturés ${num(v, 1)} g (max ${max})`, `saturated fat ${point(num(v, 1))} g (max ${max})`),
  sel: (v: number, max: number) => t(`sel ${num(v, 1)} g (max ${max})`, `salt ${point(num(v, 1))} g (max ${max})`),
  fibres: (v: number, min: number) => t(`fibres ${num(v, 1)} g (min ${min})`, `fiber ${point(num(v, 1))} g (min ${min})`),
}

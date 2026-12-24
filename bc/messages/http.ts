import type { Texte } from "../messages.ts"
import { t } from "../messages.ts"

// Les erreurs de l'API (HttpError) : un identifiant par message, les paramètres typés par la fonction
export const http = {
  corpsTropVolumineux: () => t("corps trop volumineux", "request body too large"),
  erreurInterne: () => t("erreur interne", "internal error"),
  erreurInterneReessayer: () => t("erreur interne, réessaie plus tard", "internal error, try again later"),
  jetonInvalide: () => t("jeton manquant ou invalide", "missing or invalid token"),
  methodeNonPrise: () => t("méthode non prise en charge", "method not supported"),
  // un champ JSON (nom français) suivi de ce qui ne va pas, déjà traduit
  champ: (chemin: string, quoi: ReturnType<typeof t>) => t(`${chemin} : ${quoi.fr}`, `${chemin}: ${quoi.en}`),
  ingredientAppris: () => t("ingrédient appris introuvable", "learned ingredient not found"),
  alimentCiqual: () => t("aliment CIQUAL inconnu", "unknown CIQUAL food"),
  codeInvitation: () => t("code d'invitation inconnu", "unknown invitation code"),
  nomTexte: () => t("nom : texte attendu", "nom: text expected"),
  nomPrenom: () => t("nom : prénom attendu", "nom: first name expected"),
  semaine: () => t("semaine introuvable", "week not found"),
  article: () => t("article introuvable", "item not found"),
  membre: () => t("membre introuvable", "member not found"),
  foyer: () => t("foyer introuvable", "household not found"),
  profilPropre: () => t("tu ne peux modifier que ton profil et ceux des personnes sans téléphone", "you can only edit your own profile and those of people without a phone"),
  aucuneRecetteChoisie: () => t("aucune recette choisie pour cette semaine", "no recipe chosen for this week"),
  aucunPlan: () => t("aucun plan validé pour cette semaine", "no confirmed plan for this week"),
  etapeEntre: (n: number) => t(`étape : entre 1 et ${n} attendue`, `étape: between 1 and ${n} expected`),
  minuteur: () => t("minuteur introuvable", "timer not found"),
  recette: () => t("recette introuvable", "recipe not found"),
  semaineChangee: () => t("la semaine vient de changer sur un autre téléphone, réessaie", "the week just changed on another phone, try again"),
  catalogueNonCharge: () => t("le catalogue de recettes n'est pas encore chargé, réessaie dans quelques minutes", "the recipe catalogue isn't loaded yet, try again in a few minutes"),
  aucuneSemaineTient: (raison: Texte) =>
    t(`aucune semaine ne tient : ${raison.fr}. Change ce réglage ou demande des idées à ton assistant`, `no week fits: ${raison.en}. Change that setting or ask your assistant for ideas`),
  recetteAbsenteSelection: () => t("recette absente de la sélection de cette semaine", "recipe not in this week's selection"),
  recetteAbsenteSemaine: () => t("recette absente de cette semaine", "recipe not in this week"),
  recetteAbsentePlan: () => t("recette absente du plan validé", "recipe not in the confirmed plan"),
  envie: () => t("envie inconnue", "unknown mood"),
  versionPubliee: () => t("aucune version publiée", "no published version"),
  pageWeb: () => t("page introuvable", "page not found"),
  icone: () => t("icône introuvable", "icon not found"),
  illustration: () => t("illustration introuvable", "illustration not found"),
  nEntre: () => t("n : entre 1 et 30", "n: between 1 and 30"),
  dateHorsPlage: (min: string, max: string) => t(`date : entre le ${min} et le ${max}`, `date: between ${min} and ${max}`),
  coursesApresCuisson: (date: string, cuisson: string) =>
    t(`courses le ${date} : après la dernière cuisson, le ${cuisson}, elles ne serviraient plus à cuisiner cette semaine`, `shopping on ${date}: after the last cooking, on ${cuisson}, it would no longer feed this week's cooking`),
  semaineFormat: () => t("semaine : format AAAA-Wss attendu", "semaine: expected format YYYY-Wnn"),
  moisFormat: () => t("mois : format AAAA-MM attendu", "mois: expected format YYYY-MM"),
  ingredientAbsent: (i: number, nom: string) => t(`ingredients.${i}.nom : « ${nom} » absent du catalogue`, `ingredients.${i}.nom: "${nom}" is not in the catalogue`),
  uniteImpossible: (i: number, unite: string, article: string) => t(`ingredients.${i}.unite : « ${unite} » impossible pour ${article}`, `ingredients.${i}.unite: "${unite}" is not possible for ${article}`),
  // la réponse d'un assistant (MCP)
  reponseForme: () => t("la réponse n'a pas la forme { recettes: [...] } attendue", "the answer doesn't have the expected { recettes: [...] } shape"),
  reponseNombre: (n: number, voulu: number) =>
    t(`la réponse contient ${n} recette${n > 1 ? "s" : ""} au lieu de ${voulu}`, `the answer contains ${n} recipe${n > 1 ? "s" : ""} instead of ${voulu}`),
  recetteSans: () => t("une recette", "a recipe"),
}

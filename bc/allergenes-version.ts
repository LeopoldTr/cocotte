// Une recette qui laisse entendre une seconde version pour d'autres personnes : « Cuire les pâtes » puis, plus loin, « Cuire les classiques pour les autres ».
// L'allergie vaut pour toute la session : un seul indice dans un seul texte, et plus aucun « sans … » de la recette ne se croit (allergenes-texte.ts).
// Dans le doute l'indice compte ; ne s'écartent que des tours de cuisine courants (« les autres ingrédients », « un grand classique »).

// ce qui suit « autres » quand il ne parle que de cuisine
const CHOSES = "ingredients|legumes|epices|aromates|herbes|elements|produits|fruits|morceaux|tranches|boulettes|feuilles|couches|plats|recettes|preparations|repas|jours|boites|portions|spices|vegetables|dishes|meals|pieces"
const GROUPE = "famille|tablee|table|maison|maisonnee|foyer|groupe|gens|convives|invites|membres|mangeurs|enfants|adultes"

const INDICES = [
  // d'autres produits : les pâtes ordinaires
  "classiques(?! (?:de la|du) (?:cuisine|repertoire|bistrot))",
  "(?<!un |ce |grand |vrai |plat |recette |cuisine )classique",
  "classics|classic (?:pasta|noodles|bread|version|ones?)",
  "(?<!est |is )normal|(?<!temperature )normale|normales|normaux",
  "ordinaires?|habituel(?:le)?s?|standards?|regular|ordinary|usual",
  "(?:les|des) traditionnel(?:le)?s",
  // d'autres personnes
  `(?<!entre )autres(?! (?:${CHOSES})\\b)`,
  `autre (?:version|variante|personne|convive|membre|moitie de la (?:${GROUPE}))`,
  `reste (?:de |du |des )(?:la |notre |votre |sa |ma )?(?:${GROUPE})`,
  "celles? (?:pour|de|des|du|d)|celui (?:pour|de|des|du|d)|ceux",
  "pour (?:nous|moi|toi|lui|elles?|eux)|for (?:us|me|him|her|them)",
  "(?:non|pas|non?t) (?:allergi|intoleran|c(?:o|oe)liaque|coeliac)[a-z]*",
  `the others|for others|other (?:people|guests|version)|every(?:one|body) else|rest of (?:the|your|our) (?:family|household|table|group|guests)`,
  // une autre version
  "(?:version|variante) (?:avec|pour|originale|traditionnelle|de base)|(?:deux|seconde|deuxieme|2) versions?|version (?:with|for)",
]
// les lettres doublées s'oublient ici aussi : « normalles »
const simple = (s: string) => s.replace(/([a-z])\1+/g, "$1")
const INDICE = new RegExp(`\\b(?:${simple(INDICES.join("|"))})\\b`)

// « pour Léo », « l'assiette de Léo » : un prénom réserve la part de quelqu'un ; ni un article ni une fête n'en est un
const PRENOM = /(?<!\p{L})(?:pour|for|assiette d(?:e |['’]))\s*(?!(?:L[ae]s?|Une?|Des?|Du|Cette|Ces?|The|A|Noël|Pâques|Christmas|Easter)(?!\p{L}))\p{Lu}\p{Ll}+/u

const aplatir = (texte: string) => simple(texte.toLowerCase().replace(/œ/g, "oe").normalize("NFD").replace(/\p{M}/gu, "").replace(/[.,;:!?…()\n]+/g, " , ").replace(/[^a-z0-9,]+/g, " "))

export const autreVersion = (texte: string): boolean => INDICE.test(aplatir(texte)) || PRENOM.test(texte)

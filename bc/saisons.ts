import type { Catalog } from "./types.ts"

// nord et sud : saisons tempérées, décalées de six mois ; tropical : pas d'hiver, le calendrier de France ne s'y applique pas
type Climat = "nord" | "sud" | "tropical"
type Lieu = { nom: string; dans: string; climat: Climat }

export const PAYS = {
  FR: { nom: "France", dans: "en France", climat: "nord" },
  BE: { nom: "Belgique", dans: "en Belgique", climat: "nord" },
  CH: { nom: "Suisse", dans: "en Suisse", climat: "nord" },
  LU: { nom: "Luxembourg", dans: "au Luxembourg", climat: "nord" },
  MC: { nom: "Monaco", dans: "à Monaco", climat: "nord" },
  DE: { nom: "Allemagne", dans: "en Allemagne", climat: "nord" },
  ES: { nom: "Espagne", dans: "en Espagne", climat: "nord" },
  IT: { nom: "Italie", dans: "en Italie", climat: "nord" },
  PT: { nom: "Portugal", dans: "au Portugal", climat: "nord" },
  NL: { nom: "Pays-Bas", dans: "aux Pays-Bas", climat: "nord" },
  GB: { nom: "Royaume-Uni", dans: "au Royaume-Uni", climat: "nord" },
  IE: { nom: "Irlande", dans: "en Irlande", climat: "nord" },
  CA: { nom: "Canada", dans: "au Canada", climat: "nord" },
  US: { nom: "États-Unis", dans: "aux États-Unis", climat: "nord" },
  MA: { nom: "Maroc", dans: "au Maroc", climat: "nord" },
  DZ: { nom: "Algérie", dans: "en Algérie", climat: "nord" },
  TN: { nom: "Tunisie", dans: "en Tunisie", climat: "nord" },
  SN: { nom: "Sénégal", dans: "au Sénégal", climat: "tropical" },
  CI: { nom: "Côte d'Ivoire", dans: "en Côte d'Ivoire", climat: "tropical" },
  CM: { nom: "Cameroun", dans: "au Cameroun", climat: "tropical" },
  MG: { nom: "Madagascar", dans: "à Madagascar", climat: "tropical" },
  MU: { nom: "Maurice", dans: "à Maurice", climat: "tropical" },
  GP: { nom: "Guadeloupe", dans: "en Guadeloupe", climat: "tropical" },
  MQ: { nom: "Martinique", dans: "en Martinique", climat: "tropical" },
  GF: { nom: "Guyane", dans: "en Guyane", climat: "tropical" },
  RE: { nom: "La Réunion", dans: "à La Réunion", climat: "tropical" },
  YT: { nom: "Mayotte", dans: "à Mayotte", climat: "tropical" },
  AU: { nom: "Australie", dans: "en Australie", climat: "sud" },
  NZ: { nom: "Nouvelle-Zélande", dans: "en Nouvelle-Zélande", climat: "sud" },
  AR: { nom: "Argentine", dans: "en Argentine", climat: "sud" },
  CL: { nom: "Chili", dans: "au Chili", climat: "sud" },
  ZA: { nom: "Afrique du Sud", dans: "en Afrique du Sud", climat: "sud" },
} as const satisfies Record<string, Lieu>
export type Pays = keyof typeof PAYS

// sans pays : la France, sans le dire au modèle
const lieu = (pays: Pays | null): { dans: string | null; climat: Climat } => (pays ? PAYS[pays] : { dans: null, climat: "nord" })

// de combien de mois décaler le calendrier de France ; null : il ne s'applique pas
const DECALAGE: Record<Climat, number | null> = { nord: 0, sud: 6, tropical: null }

// Le mois dont le calendrier de France vaut pour ce lieu : six mois plus tard dans l'hémisphère sud, aucun sous les tropiques.
export function moisSaison(mois: number, pays: Pays | null): number | null {
  const d = DECALAGE[lieu(pays).climat]
  return d === null ? null : ((mois + d - 1) % 12) + 1
}

// Les fruits et légumes frais du catalogue de saison ce mois-là en France.
export const produitsDuMois = (catalog: Catalog, mois: number) => Object.keys(catalog).filter((nom) => catalog[nom].saison?.includes(mois))

// Ce que dit le prompt de génération : où est le foyer et, en France métropolitaine seulement, ses produits du mois.
export function saison(catalog: Catalog, mois: number, pays: Pays | null): { dans: string | null; produits: string[] } {
  return { dans: lieu(pays).dans, produits: (pays ?? "FR") === "FR" ? produitsDuMois(catalog, mois) : [] }
}

// Les ingrédients de saison ailleurs qu'en ce mois ; aucun quand le calendrier ne s'applique pas.
export const horsSaison = (noms: string[], catalog: Catalog, mois: number | null) =>
  mois === null ? [] : noms.filter((nom) => catalog[nom]?.saison && !catalog[nom].saison.includes(mois))

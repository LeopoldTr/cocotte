// Le match du foyer sur une recette, d'après les avis de ceux qui votent (les membres avec téléphone)
export type Avis = { membre: string; avis: "aime" | "passe" }
export type AvisFoyer = "match" | "a_convaincre" | null

// tous aiment → match ; au moins un aime, personne n'a passé → à convaincre
export function avisFoyer(avis: Avis[], votants: string[]): AvisFoyer {
  const vus = avis.filter((a) => votants.includes(a.membre))
  const aiment = new Set(vus.filter((a) => a.avis === "aime").map((a) => a.membre)).size
  if (aiment === 0) return null
  if (aiment === votants.length) return "match"
  return vus.some((a) => a.avis === "passe") ? null : "a_convaincre"
}

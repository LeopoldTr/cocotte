// Les textes que l'API montre à l'utilisateur, dans les deux langues gérées. Le français est la langue source ; les identifiants, routes, champs JSON et valeurs en base restent français.
const LANGUES = ["fr", "en"] as const
export type Langue = (typeof LANGUES)[number]
export type Texte = Record<Langue, string>

export const t = (fr: string, en: string): Texte => ({ fr, en })
// un nombre déjà formaté à la française (« 1,5 ») lu à l'anglaise (« 1.5 »)
export const point = (n: string) => n.replace(",", ".")
// une quantité écrite à la française (« 1,5 pièce ») lue à l'anglaise (« 1.5 piece »)
export const quantiteEn = (q: string) => point(q).replace(/pièce/g, "piece")
// « titre : texte » à la française, « titre: texte » à l'anglaise
export const deuxPoints = (langue: Langue, titre: string, texte: string) => (langue === "fr" ? `${titre} : ${texte}` : `${titre}: ${texte}`)
export const rendre = (textes: Texte[], langue: Langue): string[] => textes.map((x) => x[langue])
// seul le français est stocké ou comparé ; l'anglais se rend à l'affichage
export const enFrancais = (textes: Texte[]): string[] => rendre(textes, "fr")

// La langue demandée par Accept-Language (q-values, « en-GB » vaut « en ») ; tout ce qui n'est pas géré tombe sur le français.
export function langueDe(acceptLanguage?: string | null): Langue {
  const demandes = (acceptLanguage ?? "")
    .split(",")
    .map((part, i) => {
      const [tag, ...params] = part.trim().split(";")
      const q = params.map((p) => /^\s*q\s*=\s*([\d.]+)\s*$/.exec(p)?.[1]).find((x) => x !== undefined)
      return { langue: tag.trim().toLowerCase().split("-")[0], q: q === undefined ? 1 : Number(q), i }
    })
    .filter((d) => d.q > 0)
    .sort((a, b) => b.q - a.q || a.i - b.i)
  return demandes.map((d) => LANGUES.find((l) => l === d.langue)).find((l) => l !== undefined) ?? "fr"
}

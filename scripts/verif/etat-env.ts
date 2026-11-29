import { readFileSync } from "node:fs"

// .verif/etat.env, écrit par launch.sh
export function lireEtat(): Record<string, string> {
  const chemin = new URL("../../.verif/etat.env", import.meta.url)
  let texte: string
  try {
    texte = readFileSync(chemin, "utf8")
  } catch {
    throw new Error("aucun environnement lancé : scripts/verif/launch.sh")
  }
  return Object.fromEntries(texte.split("\n").flatMap((l) => (l.includes("=") ? [[l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1)]] : [])))
}

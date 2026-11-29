// Style des messages de commit du dépôt : impératif, minuscule, sans point final, sans préfixe conventional
import { readFileSync } from "node:fs"

const titre = readFileSync(process.argv[2], "utf8").split("\n")[0]
const fautes = [
  [/^[A-Z]/, "commence en minuscule"],
  [/\.$/, "retire le point final"],
  [/^[a-z]+(\(.+\))?!?: /, "pas de préfixe conventional (feat:, fix:…) : écris directement l'action à l'impératif"],
  [/^\s*$/, "message vide"],
] as const

const exempte = /^(Merge|Revert|fixup!|squash!)/.test(titre)
const erreurs = exempte ? [] : fautes.filter(([motif]) => motif.test(titre)).map(([, faire]) => faire)
if (erreurs.length) {
  console.error(`« ${titre} » : ${erreurs.join(" ; ")} — ex. « share ticked shopping items between phones »`)
  process.exit(1)
}

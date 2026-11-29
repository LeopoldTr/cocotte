// Les textes visibles écrits en dur dans le Dart de l'app : un littéral avec des lettres passé à Text(…), snack(…), tooltip: …, label: …
// Lu par scripts/gardes.ts ; les textes se lisent par context.t (traduction hors widget), jamais en littéral.
export type TexteEnDur = { ligne: number; texte: string }

// l'argument de ces appels est un texte à l'écran
const APPELS = /\b(?:Text|SelectableText|TextSpan|Tab|EmptyCard|Alerte|Etiquette|snack)\s*\(/g
// ces paramètres nommés portent un texte à l'écran ou lu par TalkBack
const PARAMETRES = /\b(?:tooltip|label|labelText|hintText|helperText|errorText|semanticsLabel|semanticLabel|titre|text|suffixText|prefixText|message|onLongPressHint|onTapHint|hint)\s*:/g
// ce qui compte pour suivre une expression : commentaires, littéraux d'une ligne, parenthèses, virgules
const JETON = /\/\/[^\n]*|'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*"|[()[\]{},]/g
const PROFONDEUR: Record<string, number> = { "(": 1, "[": 1, "{": 1, ")": -1, "]": -1, "}": -1 }

// les `${…}` d'un littéral sont du code, pas du texte : on les efface du plus profond au plus haut, sans bouger les positions
function sansInterpolations(src: string): string {
  const efface = src.replace(/\$\{[^{}]*\}/g, (m) => m.replace(/[^\n]/g, " "))
  return efface === src ? src : sansInterpolations(efface)
}

const finExpression = (jeton: string, prof: number) => prof === 0 && /^[,)\]}]$/.test(jeton)

// les jetons de l'expression qui commence en debut, jusqu'à sa virgule ou sa parenthèse fermante, avec leur profondeur
function* jetons(src: string, debut: number) {
  let prof = 0
  for (const m of src.slice(debut).matchAll(JETON)) {
    if (finExpression(m[0], prof)) return
    prof += PROFONDEUR[m[0]] ?? 0
    yield { jeton: m[0], pos: debut + m.index, prof }
  }
}

// x == 'midi' compare, il n'affiche rien
const comparaison = (src: string, debut: number, fin: number) => /(?:==|!=)\s*$/.test(src.slice(Math.max(0, debut - 4), debut)) || /^\s*(?:==|!=)/.test(src.slice(fin, fin + 6))

// ce qui reste d'un littéral une fois ôtés ses échappements et ses `$nom` : le texte écrit à la main
const ecrit = (litteral: string) => litteral.slice(1, -1).replace(/\\u\{[^}]*\}|\\u[0-9a-fA-F]{4}|\\x[0-9a-fA-F]{2}|\\.|\$\w+/g, " ")

function litteraux(src: string, debut: number) {
  return [...jetons(src, debut)]
    .filter((j) => j.prof === 0 && /^['"]/.test(j.jeton) && !comparaison(src, j.pos, j.pos + j.jeton.length))
    .map((j) => ({ pos: j.pos, texte: ecrit(j.jeton) }))
    .filter((l) => /\p{L}/u.test(l.texte))
}

// une ligne qui n'est qu'un commentaire : son Text('…') d'exemple n'est pas du code
const enCommentaire = (src: string, pos: number) => /^\s*\/\//.test(src.slice(src.lastIndexOf("\n", pos) + 1, pos))

export function textesEnDur(brut: string): TexteEnDur[] {
  const src = sansInterpolations(brut)
  const trouves = [APPELS, PARAMETRES]
    .flatMap((motif) => [...src.matchAll(motif)])
    .filter((m) => !enCommentaire(src, m.index))
    .flatMap((m) => litteraux(src, m.index + m[0].length))
  const parPosition = new Map(trouves.map((l) => [l.pos, l.texte.trim()]))
  return [...parPosition].sort((a, b) => a[0] - b[0]).map(([pos, texte]) => ({ ligne: src.slice(0, pos).split("\n").length, texte }))
}

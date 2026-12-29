// Gardes du dépôt : chaque erreur revenue deux fois devient une règle ici, avec quoi faire et pourquoi.
// Lancé par le hook pre-commit et la CI : `node scripts/gardes.ts`.
import { execFileSync } from "node:child_process"
import { readFileSync, statSync } from "node:fs"
import { textesEnDur } from "./textes-en-dur.ts"

type Interdit = { id: string; fichiers: RegExp; sauf?: RegExp; motif: RegExp; faire: string; pourquoi: string }
type Epingle = { id: string; fichier: string; motif: RegExp; pourquoi: string }

const LIGNES_MAX = 400
// dette à découper : la limite de chaque fichier ne peut que baisser (celles des .ts sont dans .oxlintrc.json)
const DART_TROP_LONGS: Record<string, number> = {}
const OCTETS_MAX = 1_000_000
const GROS_AUTORISES = new Set<string>()

const DART_LIB = /^app\/lib\/.*\.dart$/
const DART_TEXTES = /^app\/lib\/(?!l10n\/).*\.dart$/
const MAESTRO = /^app\/maestro\/.*\.ya?ml$/
const INTERDITS: Interdit[] = [
  {
    id: "pglite",
    fichiers: /\.ts$/,
    sauf: /^(server\/bases-tests|scripts\/gardes)\.ts$/,
    motif: /new PGlite\(/,
    faire: "prends baseMigree() ou baseVide() de server/bases-tests.ts",
    pourquoi: "une base créée dans chaque fichier de test lui coûtait 1 Go : cinq en parallèle dépassaient les 6 Go des runners, tués trois fois le 2026-12-29",
  },
  {
    id: "prefixe-probleme",
    fichiers: /^(server\/[^/]+\.ts|bc\/[^/]+\.ts|app\/lib\/.*\.dart)$/,
    sauf: /\.test\.ts$/,
    motif: /startsWith\(["'`]\[|\^\\\[/,
    faire: "lis code, bloquante et texte du Probleme (bc/problemes.ts) ; enClair() pour le texte « [code] texte » du LLM et de la CLI",
    pourquoi: "la gravité était redevinée par regex sur le préfixe dans 5 fichiers : une catégorie ajoutée ou mal tapée changeait la gravité en silence",
  },
  {
    id: "snackbar",
    fichiers: DART_LIB,
    sauf: /^app\/lib\/core\/ui\.dart$/,
    motif: /(?<![A-Za-z])SnackBar\s*\(/,
    faire: "utilise snack(texte, action: …) de core/ui.dart",
    pourquoi: "une SnackBar avec action sans persist: false reste affichée sous TalkBack et masque « Valider » (ec6efed, #25)",
  },
  {
    id: "insecable",
    fichiers: /^app\/lib\/l10n\/app_fr\.arb$/,
    motif: / [?!»]|« /,
    faire: "mets une espace insécable (U+00A0) avant ? ! » et après «",
    pourquoi: "sur certaines largeurs, le « ? » de « On cuisine quoi samedi ? » passait seul à la ligne",
  },
  {
    id: "decimal",
    fichiers: DART_LIB,
    sauf: /^app\/lib\/core\/weeks\.dart$/,
    motif: /toStringAsFixed/,
    faire: "utilise decimal(n, chiffres), partsTexte ou euros",
    pourquoi: "la virgule décimale a été refaite à la main dans 5 commits et oubliée à chaque nouvel écran",
  },
  {
    id: "pluriel",
    fichiers: DART_LIB,
    motif: />\s*1\s*\?\s*'[sx]'\s*:\s*''/,
    faire: "écris le pluriel en ICU dans app_fr.arb et app_en.arb ({n, plural, one{…} other{…}}) et lis-le par context.t",
    pourquoi: "les pluriels faits à la main divergeaient d'un écran à l'autre (533d7cc)",
  },
  {
    id: "maintenant",
    fichiers: DART_LIB,
    sauf: /^app\/lib\/core\/state\.dart$/,
    motif: /DateTime\.now\(\)/,
    faire: "lis l'heure via AppState.maintenant",
    pourquoi: "l'horloge doit rester injectable : les tests dépendaient du jour réel (f851cc7)",
  },
  {
    id: "material",
    fichiers: /^app\/.*\.dart$/,
    motif: /package:flutter\/material\.dart/,
    faire: "importe package:material_ui/material_ui.dart",
    pourquoi: "l'app utilise le paquet Material autonome (839d968)",
  },
  {
    id: "champ-bordure",
    fichiers: DART_LIB,
    sauf: /^app\/lib\/core\/theme\.dart$/,
    motif: /OutlineInputBorder\(/,
    faire: "laisse la bordure à inputDecorationTheme (core/theme.dart)",
    pourquoi: "une bordure locale remplace celle du thème : les champs se contredisaient d'un écran à l'autre",
  },
  {
    id: "couleur",
    fichiers: DART_LIB,
    sauf: /^app\/lib\/core\/couleurs\.dart$/,
    motif: /\bColor\s*\(\s*0x|\bColor\.from\w*\(|\bColors\.(?!transparent\b)\w+/,
    faire: "prends un rôle de Theme.of(context).colorScheme, une Teinte ou un Email ; une couleur qui manque s'ajoute dans core/couleurs.dart",
    pourquoi: "la palette « gourmande » ne tient que si chaque couleur passe par le thème (clair et sombre)",
  },
  {
    id: "arrondi",
    fichiers: DART_LIB,
    // dessins.dart : la géométrie des pictogrammes des onglets, pas des rayons d'interface
    sauf: /^app\/lib\/core\/(theme|dessins)\.dart$/,
    motif: /\b(BorderRadius\.circular|Radius\.circular)\s*\(/,
    faire: "utilise Arrondi.petit, Arrondi.moyen ou Arrondi.grand (core/theme.dart)",
    pourquoi: "10 rayons locaux (2, 8, 12, 16, 24) se contredisaient d'un écran à l'autre",
  },
  {
    id: "gras",
    fichiers: DART_LIB,
    motif: /FontWeight\.bold\b/,
    faire: "utilise le style du thème (titleSmall…) ou FontWeight.w800, la graisse forte de Figtree",
    pourquoi: "bold (w700) ne correspond à aucune graisse des titres du thème",
  },
  {
    id: "glyphe",
    fichiers: DART_LIB,
    motif: /(?<![\w.])Icons\.\w+/,
    faire: "un fait ou un en-tête prend un Picto (core/pictos.dart) ; un bouton, un onglet ou un petit statut prend un LucideIcons.* (LucideIcons600 pour l'état actif)",
    pourquoi: "une seule famille de glyphes, au trait arrondi de Lucide, à côté des illustrations gouache",
  },
  {
    id: "maestro-onglet",
    fichiers: MAESTRO,
    motif: /Onglet \d+ sur \d+/,
    faire: 'vise l\'onglet par { id: "onglet-semaine" } (onglet-courses, onglet-cuisine, onglet-recettes, fiche-nutrition…)',
    pourquoi: "« Onglet N sur 3 » est devenu « sur 4 » avec l'onglet Recettes (#79) et fusionne avec le libellé et le badge en un seul nœud",
  },
  {
    id: "tutoiement",
    fichiers: /^(app\/(lib|maestro|test)\/.*\.(dart|ya?ml|arb)|server\/pages\/.*\.html|app\/android\/fastlane\/metadata\/.*\.txt)$/,
    motif: /(?<![\p{L}])([Vv]ous|[Vv]otre|[Vv]os)(?![\p{L}])/u,
    faire: "tutoie : tu, ton, ta, tes (« Quel jour cuisines-tu ? »)",
    pourquoi: "l'app mélangeait tu et vous d'un écran à l'autre ; on tutoie partout (2026-11-02)",
  },
]

// tapOn & co. visent un id: Flutter fusionne titre, sous-titre et « Onglet N sur 4 » en un seul nœud d'accessibilité
const VISEE = /^(\s*)-\s*(tapOn|doubleTapOn|longPressOn|scrollUntilVisible):\s*(.*)$/
const SELECTEUR_TEXTE = /^\s*(text|element|below|above|leftOf|rightOf|childOf|containsChild):\s*(.*)$/
const ignoree = (ligne: string) => /^\s*(#|$)/.test(ligne) || /#\s*texte\s*:/.test(ligne)
const texteInterdit = (valeur: string) => valeur !== "" && !valeur.startsWith("{") && !valeur.startsWith('"(?s).*')
const enAccolades = (valeur: string) => /^\{.*\btext:/.test(valeur)
const commande = (ligne: string) => VISEE.exec(ligne)?.[3]
const sousCle = (ligne: string, sous: boolean) => (sous ? SELECTEUR_TEXTE.exec(ligne)?.[2] : undefined)
// la valeur visée par la commande elle-même, ou par une clé de sélecteur sous elle
const valeurVisee = (ligne: string, sous: boolean) => (commande(ligne) ?? sousCle(ligne, sous) ?? "").replace(/\s+#.*$/, "")
const parTexte = (valeur: string) => texteInterdit(valeur) || enAccolades(valeur)
// le retrait de la commande de visée en cours ; Infinity hors d'une commande
const prochainRetrait = (ligne: string, r: number, retrait: number) => (VISEE.test(ligne) ? r : r > retrait ? retrait : Infinity)

function verifierMaestro(f: string, lignes: string[]) {
  let retrait = Infinity
  lignes.forEach((ligne, i) => {
    if (ignoree(ligne)) return
    const r = ligne.search(/\S/)
    retrait = prochainRetrait(ligne, r, retrait)
    if (parTexte(valeurVisee(ligne, r > retrait))) {
      erreurs.push(
        `${f}:${i + 1} [maestro-texte] vise l'élément par { id: "…" } (Semantics(identifier:) dans app/lib), garde le texte pour vérifier un contenu ("(?s).*fragment.*") ; ` +
          "exception : un commentaire « # texte : raison » sur la ligne (action de SnackBar) — Flutter fusionne titre, sous-titre et « Onglet N sur 4 » en un seul nœud : un texte exact a cassé 5 flows en une journée",
      )
    }
  })
}

const EPINGLES: Epingle[] = [
  {
    id: "snack-persist",
    fichier: "app/lib/core/ui.dart",
    motif: /SnackBar\(content: Text\(texte\), persist: false/,
    pourquoi: "snack() est la seule SnackBar de l'app : sans persist: false, celles avec action restent affichées sous TalkBack",
  },
  {
    id: "horloge-postgres",
    fichier: "server/postgres.test.ts",
    motif: /now: \(\) => new Date\("/,
    pourquoi: "sans horloge figée, la semaine testée n'est pas servie en entier selon le jour où la CI tourne (f851cc7)",
  },
]

const erreurs: string[] = []
const fichiers = execFileSync("git", ["ls-files", "--cached", "--others", "--exclude-standard"], { encoding: "utf8" }).split("\n").filter(Boolean)
const lire = (f: string) => readFileSync(f, "utf8")
const existe = (f: string) => statSync(f, { throwIfNoEntry: false })?.isFile() ?? false

for (const f of fichiers.filter(existe)) {
  if (statSync(f).size > OCTETS_MAX && !GROS_AUTORISES.has(f)) {
    erreurs.push(`${f} [gros-fichier] ${statSync(f).size} octets > ${OCTETS_MAX} : ne versionne pas ce fichier (ajoute-le au .gitignore) — un dump Docker de 541 Mo est déjà passé par git add -A`)
  }
  const regles = INTERDITS.filter((r) => r.fichiers.test(f) && !r.sauf?.test(f))
  if (regles.length === 0 && !f.endsWith(".dart")) continue
  const lignes = lire(f).split("\n")
  if (MAESTRO.test(f)) verifierMaestro(f, lignes)
  lignes.forEach((ligne, i) => {
    if (/^\s*(\/\/|#)/.test(ligne)) return
    for (const r of regles) if (r.motif.test(ligne)) erreurs.push(`${f}:${i + 1} [${r.id}] ${r.faire} — ${r.pourquoi}`)
  })
  if (DART_TEXTES.test(f)) verifierTextes(f, lignes.join("\n"))
  if (f.endsWith(".dart")) verifierTaille(f, lignes.length - (lignes.at(-1) === "" ? 1 : 0), DART_TROP_LONGS[f])
}

for (const e of EPINGLES) {
  if (!existe(e.fichier) || !e.motif.test(lire(e.fichier))) erreurs.push(`${e.fichier} [${e.id}] ligne épinglée introuvable (${e.motif}) — ${e.pourquoi}`)
}

// runners sur le serveur de prod : un job de pull_request qui y tourne porte la condition, seule ou « (condition) && (…) »
const SANS_FORK = "github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository"
for (const f of fichiers.filter((f) => /^\.github\/workflows\/.*\.ya?ml$/.test(f) && existe(f))) {
  const [entete, jobs = ""] = lire(f).split(/^jobs:.*$/m)
  if (!/^[^#\n]*\bpull_request\b/m.test(entete)) continue
  for (const job of jobs.split(/^  (?=[\w-]+:\s*$)/m).slice(1)) {
    if (/^ {4}runs-on: *(ubuntu|macos|windows)-/m.test(job)) continue
    const si = /^ {4}if: *(.*)$/m.exec(job)?.[1] ?? ""
    if (si !== SANS_FORK && !si.startsWith(`(${SANS_FORK}) && (`)) {
      erreurs.push(`${f} [fork] job ${job.split(":")[0]} : ajoute « if: ${SANS_FORK} » (avec d'autres conditions : « (celle-ci) && (…) ») — le dépôt est public, la PR d'un fork tournerait sur le serveur de prod`)
    }
  }
}

// les limites .ts tolérées vivent dans .oxlintrc.json ; on vérifie qu'elles collent à la taille réelle
const oxlint = JSON.parse(lire(".oxlintrc.json")) as { overrides: { files: string[]; rules: Record<string, unknown> }[] }
for (const o of oxlint.overrides) {
  const regle = o.rules["max-lines"]
  if (!Array.isArray(regle)) continue
  const max = (regle[1] as { max: number }).max
  for (const f of o.files) {
    const n = lire(f).split("\n").length - 1
    if (n < max) erreurs.push(baisser(f, n, ".oxlintrc.json"))
  }
}

// la baseline fallow ne se régénère que sur des déplacements : elle ne compte jamais plus de constats que sur main
const BASELINE = ".fallow/health-baseline.json"
const constats = (json: string) =>
  Object.values((JSON.parse(json) as { finding_counts: Record<string, Record<string, { count: number }>> }).finding_counts)
    .flatMap((f) => Object.values(f))
    .reduce((s, c) => s + c.count, 0)
const baselineMain = ((): string | null => {
  try {
    return execFileSync("git", ["show", `origin/main:${BASELINE}`], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] })
  } catch {
    return null
  }
})()
if (baselineMain !== null && constats(lire(BASELINE)) > constats(baselineMain)) {
  erreurs.push(`${BASELINE} [baseline] ${constats(lire(BASELINE))} constats > ${constats(baselineMain)} sur origin/main : corrige la complexité introduite au lieu de l'ajouter à la baseline`)
}

// migrate() applique les fichiers dans l'ordre des noms : deux mêmes numéros, l'ordre dépend du nom choisi
const MIGRATIONS_DOUBLES_APPLIQUEES = "018_catalogue_avis.sql 018_pays.sql" // déjà en prod : les renommer les rejouerait
const migrations = Object.groupBy(fichiers.filter((f) => /^server\/migrations\/.*\.sql$/.test(f) && existe(f)).map((f) => f.split("/")[2]), (f) => String(parseInt(f, 10)))
for (const [numero, noms = []] of Object.entries(migrations)) {
  if (noms.length < 2 || noms.sort().join(" ") === MIGRATIONS_DOUBLES_APPLIQUEES) continue
  erreurs.push(`server/migrations [migration-double] numéro ${numero} pris par ${noms.join(" et ")} : renumérote la nouvelle après la dernière`)
}

function verifierTextes(f: string, src: string) {
  for (const { ligne, texte } of textesEnDur(src)) {
    erreurs.push(
      `${f}:${ligne} [texte-en-dur] « ${texte} » : ajoute une clé dans app/lib/l10n/app_fr.arb ET app_en.arb et lis-la par context.t.<clé> (traduction.<clé> hors widget) — ` +
        "un texte écrit en dur reste en français sur un téléphone anglais, et personne ne le voit en relisant le français",
    )
  }
}

function verifierTaille(f: string, n: number, tolere: number | undefined) {
  const max = tolere ?? LIGNES_MAX
  if (n > max) erreurs.push(`${f} [taille] ${n} lignes > ${max} : découpe le fichier (un dossier par feature) avant d'y ajouter du code`)
  if (relachee(n, tolere)) erreurs.push(baisser(f, n, "scripts/gardes.ts"))
}

function relachee(n: number, tolere: number | undefined) {
  return tolere !== undefined && n < tolere
}

function baisser(f: string, n: number, ou: string) {
  return `${f} [taille] ${n} lignes : baisse sa limite à ${Math.max(n, LIGNES_MAX)} dans ${ou} (la dette ne peut que baisser)${n <= LIGNES_MAX ? ", ou retire l'exception" : ""}`
}

if (erreurs.length) {
  console.error(erreurs.join("\n"))
  console.error(`\n${erreurs.length} garde(s) en échec.`)
  process.exit(1)
}

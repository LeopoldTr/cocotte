import assert from "node:assert/strict"
import { test } from "node:test"
import { textesEnDur } from "./textes-en-dur.ts"

const textes = (src: string) => textesEnDur(src).map((t) => t.texte.replace(/\s+/g, " "))

test("un texte écrit en dur dans un appel d'affichage est relevé", () => {
  assert.deepEqual(textes("child: const Text('Enregistrer'),"), ["Enregistrer"])
  assert.deepEqual(textes("snack('Étape non enregistrée', action: x)"), ["Étape non enregistrée"])
  assert.deepEqual(textes("IconButton(tooltip: 'Partager la liste', icon: i)"), ["Partager la liste"])
  assert.deepEqual(textes("InputDecoration(labelText: \"Ajouter un article\", isDense: true)"), ["Ajouter un article"])
  assert.deepEqual(textes("Semantics(label: 'Étape ${n + 1}, ${a['x']} faite')"), ["Étape , faite"])
})

test("un texte à l'écran choisi par une condition est relevé", () => {
  assert.deepEqual(textes("Text(depense == null ? 'Noter' : 'Modifier')"), ["Noter", "Modifier"])
  assert.deepEqual(textes("Text(\n  'Il reste à ranger',\n  style: s)"), ["Il reste à ranger"])
  assert.deepEqual(textes("GroupeCourses(titre: 'Ajouts', lignes: l)"), ["Ajouts"])
  assert.deepEqual(textes("TextSpan(text: 'Bonjour')"), ["Bonjour"])
})

test("ce qui passe par context.t, un identifiant ou une comparaison n'est pas un texte en dur", () => {
  assert.deepEqual(textes("Text(context.t.annuler)"), [])
  assert.deepEqual(textes("Text(moment == 'midi' ? t.semCreneauMidi : t.semCreneauSoir)"), [])
  assert.deepEqual(textes("Semantics(identifier: 'courses-ajout', child: Text(a['nom']))"), [])
  assert.deepEqual(textes("Text('${p['nom']} · $x')"), [])
  assert.deepEqual(textes("Text('$nbPanier')"), [])
  assert.deepEqual(textes("InputDecoration(suffixText: '€')"), [])
  assert.deepEqual(textes("Text(t.foo('abc'))"), [])
  assert.deepEqual(textes("// Text('Un commentaire')\nfinal x = 1;"), [])
})

test("la ligne du texte est celle du littéral", () => {
  assert.deepEqual(textesEnDur("a\nb\nText('Salut')"), [{ ligne: 3, texte: "Salut" }])
})

import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { data, menu, plat } from "./fixtures.ts"
import { t } from "./messages.ts"
import { alerte, enClair, erreur, uniques } from "./problemes.ts"
import type { Code } from "./problemes.ts"

test("severity is decided in bc: blocking categories only block as errors, an alert never blocks", () => {
  const bloquantes: Code[] = ["catalogue", "allergene", "exclu", "conservation", "repas", "regime", "doublon"]
  const autres: Code[] = ["portions", "structure", "budget", "session", "historique", "schéma", "étape", "équilibre"]
  assert.ok(bloquantes.every((c) => erreur(c, t("x", "x")).bloquante))
  assert.ok(autres.every((c) => !erreur(c, t("x", "x")).bloquante))
  assert.equal(alerte("repas", t("x", "x")).bloquante, false)
})

test("the text form is « [code] texte », and duplicates collapse on it", () => {
  assert.equal(enClair(erreur("à éviter", t("Dinde : tomate — Inès n'aime pas", "x"))), "[à éviter] Dinde : tomate — Inès n'aime pas")
  assert.deepEqual(uniques([erreur("budget", t("1 € > 0 €", "€1 > €0")), erreur("budget", t("1 € > 0 €", "€1 > €0")), alerte("reste", t("riz", "rice"))]), [erreur("budget", t("1 € > 0 €", "€1 > €0")), alerte("reste", t("riz", "rice"))])
})

test("check returns problems as objects and the CLI report keeps the bracketed text", () => {
  const r = check(menu({ plats: [plat({ ingredients: [{ nom: "licorne", qte: 1, unite: "g" }] })] }), data())
  const inconnu = {
    code: "catalogue",
    bloquante: true,
    texte: 'ingrédient inconnu : "licorne" (Dinde au riz)',
    textes: { fr: 'ingrédient inconnu : "licorne" (Dinde au riz)', en: 'unknown ingredient: "licorne" (Dinde au riz)' },
  }
  assert.deepEqual(r.errors.find((e) => e.code === "catalogue"), inconnu)
  assert.match(r.out, /^ERREURS \(\d+\)\n(- .*\n)*- \[catalogue\] ingrédient inconnu : "licorne" \(Dinde au riz\)$/m)
  assert.ok(r.out.split("\n").filter((l) => l.startsWith("- [")).length >= r.errors.length + r.warnings.length)
})

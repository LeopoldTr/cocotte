import { test } from "node:test"
import assert from "node:assert/strict"
import { check } from "./check.ts"
import { data, foyer, menu, plat } from "./fixtures.ts"
import { ordonnancer } from "./session.ts"
import type { Menu, Step } from "./types.ts"
import { enClair } from "./problemes.ts"

// Deux recettes qui partagent la découpe des aubergines, chacune avec sa coupe.
const orchestre = (over: Partial<Step>[] = []): Menu => {
  const caponata = plat({ id: "b", nom: "Caponata", cuisine: "indienne", ingredients: [{ nom: "aubergine", qte: 200, unite: "g" }, { nom: "oignon", qte: 150, unite: "g" }] })
  const session: Step[] = [
    {
      id: "s1",
      titre: "Aubergines : 2 coupes",
      texte: "Couper 600 g d'aubergine : 400 g en dés de 2 cm pour la dinde, 200 g en rondelles de 1 cm pour la caponata.",
      min: 10,
      actif: 10,
      attente: 0,
      apres: [],
      poste: "aucun",
      pour: ["a", "b"],
      utilise: [
        { plat: "a", nom: "aubergine", qte: 400, unite: "g", coupe: "dés de 2 cm" },
        { plat: "b", nom: "aubergine", qte: 200, unite: "g", coupe: "rondelles de 1 cm" },
      ],
    },
    {
      id: "s2",
      titre: "Dinde au four",
      texte: "Mélanger 260 g de filet de dinde, 160 g de riz basmati et les dés d'aubergine, enfourner 30 min à 200 °C.",
      min: 35,
      actif: 5,
      attente: 30,
      apres: ["s1"],
      poste: "four",
      pour: ["a"],
      utilise: [
        { plat: "a", nom: "filet de dinde", qte: 260, unite: "g", coupe: "" },
        { plat: "a", nom: "riz basmati", qte: 160, unite: "g", coupe: "" },
      ],
    },
    {
      id: "s3",
      titre: "Caponata",
      texte: "Faire revenir 150 g d'oignon émincé avec les rondelles d'aubergine 10 min à feu moyen.",
      min: 10,
      actif: 10,
      attente: 0,
      apres: ["s1"],
      poste: "plaque",
      pour: ["b"],
      utilise: [{ plat: "b", nom: "oignon", qte: 150, unite: "g", coupe: "émincé" }],
    },
  ]
  return menu({ plats: [plat(), caponata], params: { portions: 4, plats: 2, budget: 100 }, session: session.map((st, i) => ({ ...st, ...over[i] })) })
}

const sessionErrs = (m: Menu) => check(m, data()).errors.map(enClair).filter((e) => /^\[(équilibre|étape)\]/.test(e))

test("an orchestrated session uses every recipe's ingredients exactly once, each with its own cut", () => {
  assert.deepEqual(sessionErrs(orchestre()), [])
  const moins = orchestre([{ utilise: [{ plat: "a", nom: "aubergine", qte: 400, unite: "g", coupe: "dés de 2 cm" }, { plat: "b", nom: "aubergine", qte: 150, unite: "g", coupe: "rondelles" }], texte: "Couper l'aubergine." }])
  assert.deepEqual(sessionErrs(moins), ["[équilibre] Caponata : aubergine 150 g utilisé sur 200 g"])
  const sansCoupe = orchestre([{ utilise: [{ plat: "a", nom: "aubergine", qte: 400, unite: "g", coupe: "dés de 2 cm" }, { plat: "b", nom: "aubergine", qte: 200, unite: "g", coupe: " " }] }])
  assert.deepEqual(sessionErrs(sansCoupe), ["[étape] étape 1 : aubergine pour 2 recettes sans la coupe de chacune"])
  // rien à couper (huile, eau, épices) : les parts suffisent
  const versee = orchestre([{ utilise: [{ plat: "a", nom: "aubergine", qte: 400, unite: "g", coupe: "" }, { plat: "b", nom: "aubergine", qte: 200, unite: "g", coupe: "" }] }])
  assert.deepEqual(sessionErrs(versee), [])
  const intrus = orchestre([{}, {}, { utilise: [{ plat: "b", nom: "oignon", qte: 150, unite: "g", coupe: "" }, { plat: "b", nom: "courgette", qte: 100, unite: "g", coupe: "" }] }])
  assert.deepEqual(sessionErrs(intrus), ["[équilibre] étape 3 : courgette n'est pas un ingrédient de Caponata"])
  // une session concaténée (sans ingrédients par étape) n'a rien à équilibrer
  assert.deepEqual(sessionErrs(menu()), [])
})

test("orchestrated steps are short, depend on earlier steps only and quote the planned quantities", () => {
  assert.deepEqual(sessionErrs(orchestre([{ apres: ["s2"] }])), ["[étape] étape 1 : dépend de « s2 », absente ou placée après"])
  assert.deepEqual(sessionErrs(orchestre([{}, {}, { actif: 16, min: 16 }])), ["[étape] étape 3 : 16 min actives, à découper (15 au plus)"])
  assert.deepEqual(sessionErrs(orchestre([{}, { texte: "Mélanger 300 g de filet de dinde et 160 g de riz basmati, enfourner 30 min." }])), [
    "[étape] étape 2 : « 300 g de filet de dinde » ne correspond pas à 260 g prévus",
  ])
  // la part d'une recette ou le total de l'étape, au gramme près, avec les milliers espacés et les kilos
  assert.deepEqual(sessionErrs(orchestre([{ texte: "Couper 0,6 kg d'aubergine : 400 g d'aubergine en dés pour la dinde, le reste en rondelles." }])), [])
})

test("a part may be quoted in pieces, and a wrong quantity in the text is reported", () => {
  const huile = (texte: string, parts: number[]): Menu => {
    const m = orchestre()
    m.plats[0].ingredients.push({ nom: "huile d'olive", qte: 20, unite: "ml" })
    m.plats[1].ingredients.push({ nom: "huile d'olive", qte: 10, unite: "ml" })
    m.session![2] = { ...m.session![2], texte, utilise: [...m.session![2].utilise!, ...parts.map((qte, i) => ({ plat: i ? "b" : "a", nom: "huile d'olive", qte, unite: "ml", coupe: "" }))] }
    m.session![2].pour = ["a", "b"]
    return m
  }
  assert.deepEqual(sessionErrs(huile("Huiler le plat avec 5 ml d'huile d'olive, verser 15 ml d'huile d'olive dans la sauce, puis 10 ml d'huile d'olive pour la caponata.", [20, 10])), [])
  const faux = huile("Faire revenir 150 g d'oignon dans 25 ml d'huile d'olive.", [20])
  faux.plats[1].ingredients.pop()
  assert.deepEqual(sessionErrs(faux), ["[étape] étape 3 : « 25 ml d'huile d'olive » ne correspond pas à 20 ml prévus"])
})

test("the schedule lets a cook work while the oven runs, and the oven holds one dish at a time", () => {
  const st = (id: string, actif: number, attente: number, apres: string[], poste = "aucun"): Step => ({ id, texte: id, min: actif + attente, actif, attente, apres, poste, pour: ["a"] })
  const libre = [st("s1", 10, 0, []), st("s2", 5, 30, ["s1"], "four"), st("s3", 10, 0, ["s1"]), st("s4", 5, 20, ["s3"], "plaque")]
  assert.equal(ordonnancer(libre, 1).duree, 50)
  assert.equal(ordonnancer(libre, 2).duree, 45)
  const four = [...libre.slice(0, 3), st("s4", 5, 20, ["s3"], "four")]
  assert.equal(ordonnancer(four, 2).duree, 70)
  // une session concaténée enchaîne les étapes de chaque recette ; deux cuisiniers prennent chacun une recette
  const concat: Step[] = [
    { texte: "x", min: 10, pour: ["a"] },
    { texte: "y", min: 20, pour: ["a"] },
    { texte: "z", min: 15, pour: ["b"] },
  ]
  assert.deepEqual([ordonnancer(concat, 1).duree, ordonnancer(concat, 2).duree], [45, 30])
})

test("session length is the scheduled duration for the household's cooks", () => {
  const m = menu({ session: [{ texte: "x", min: 130, pour: ["a"] }, { texte: "y", min: 130, pour: ["b"] }], plats: [plat(), plat({ id: "b", nom: "Autre", cuisine: "indienne" })], params: { portions: 4, plats: 2, budget: 100 } })
  assert.equal(check(m, data()).session_min, 260)
  assert.equal(check(m, data({ foyer: { ...foyer, cuisiniers: 2 } })).session_min, 130)
})

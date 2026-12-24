import { lookup } from "./catalogue.ts"
import { momentT, nomDuJourT } from "./calendrier.ts"
import { msgControles as msg } from "./messages/controles.ts"
import { t } from "./messages.ts"
import type { Langue, Texte } from "./messages.ts"
import { animal } from "./regimes.ts"
import type { Catalog, Menu, Moment, Result } from "./types.ts"

// ponytail: facteur moyen observé entre déroulé organisé et recettes bout à bout ; à recalculer sur les vrais déroulés
export const dureeBatch = (sessionMin: number) => Math.round((sessionMin * 0.6) / 5) * 5

const USTENSILES = ["four", "poêle", "casserole", "cocotte", "sauteuse", "wok", "plaque", "saladier", "bocal", "râpe", "mixeur", "blender", "passoire", "fouet", "planche"]
// « cocotte de 8 L », « plaque 40x30 » : une taille dans les mots qui suivent l'ustensile
const TAILLE = /^[^.;:,]{0,20}?(\d+(?:[,.]\d+)?\s?(?:L|litres?|cm)|\d+\s?[×x]\s?\d+(?:\s?cm)?)(?!\p{L})/iu
const echapper = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")

// Les ustensiles cités dans les étapes (mots-clés comme l'app, plus le matériel du foyer), avec leur taille quand le texte la donne
function ustensiles(textes: string[], materiel: string[]): string[] {
  const vus = new Set<string>()
  for (const u of new Set([...USTENSILES, ...materiel.map((x) => x.toLowerCase())])) {
    const re = new RegExp(`(?<!\\p{L})${echapper(u)}s?(?!\\p{L})`, "giu")
    for (const t of textes)
      for (const m of t.matchAll(re)) {
        const taille = TAILLE.exec(t.slice(m.index + m[0].length))?.[1]
        vus.add(taille ? `${u} ${taille.replace(/\s?[×x]\s?/, "×")}` : u)
      }
  }
  // « cocotte » seule disparaît quand « cocotte 8 L » est cité
  return [...vus].filter((v) => ![...vus].some((w) => w.startsWith(`${v} `)))
}

export type Controle = { cle: string; ok: boolean; titre: string; detail: string }
type Brut = { cle: string; ok: boolean; titre: Texte; detail: Texte }
const heures = (min: number) => (min < 60 ? `${min} min` : `${Math.floor(min / 60)} h${min % 60 ? ` ${String(min % 60).padStart(2, "0")}` : ""}`)
// « a · b » dans chaque langue
const joint = (xs: Texte[], sep: string) => t(xs.map((x) => x.fr).join(sep), xs.map((x) => x.en).join(sep))

// Place inconnue : on ne peut pas dire que ça rentre, on le signale sans bloquer.
function congelateur(congelees: number, place: number | null): Brut {
  const { titre, rien, aCongeler, placeInconnue, place: avecPlace } = msg.congelateur
  if (!congelees) return { cle: "congelateur", ok: true, titre: titre(), detail: rien() }
  const portions = aCongeler(congelees)
  if (place === null) return { cle: "congelateur", ok: false, titre: titre(), detail: placeInconnue(portions) }
  return { cle: "congelateur", ok: congelees <= place, titre: titre(), detail: avecPlace(portions, place) }
}

// Ce qu'on relit avant de valider, sur le plan provisoire ; seules les erreurs bloquantes (apercu.erreurs) empêchent de valider
export function controles(
  o: {
    menu: Menu
    r: Result
    couverts: { servis: number; total: number; manquants: { jour: number; moment: Moment; noms: string[] }[] }
    budget: number
    duree_max: number
    congelateur: number | null
    materiel: string[]
    textes: string[]
    catalogue: Catalog
    sel_max: number
    allergique: boolean
  },
  langue: Langue = "fr",
): Controle[] {
  const { r, couverts } = o
  const duree = dureeBatch(r.session_min)
  const congelees = r.planning.reduce((s, j) => s + j.repas.reduce((t, x) => t + (x.congele ? x.parts : 0), 0), 0)
  const allergies = r.errors.filter((e) => e.code === "allergene").map((e) => e.textes)
  const etiquettes = [...r.courses, ...r.placard].filter((x) => x.verifier.length).length
  const items = o.menu.plats.flatMap((p) => p.ingredients.flatMap((l) => lookup(o.catalogue, l.nom)?.[1] ?? []))
  const equilibre = [
    ...(items.some(animal("poisson")) ? [] : [msg.equilibre.pasDePoisson()]),
    ...(items.some((it) => it.cat.startsWith("legumineuse")) ? [] : [msg.equilibre.pasDeLegumineuses()]),
    ...r.nutrition.filter((x) => x.portion.sel > o.sel_max).map((x) => msg.equilibre.tropSale(x.plat, x.portion.sel)),
  ]
  const manque = couverts.manquants.map((x) => {
    const [jour, moment] = [nomDuJourT(o.menu, x.jour), momentT(x.moment)]
    return t(`${jour.fr} ${moment.fr} (${x.noms.join(", ")})`, `${jour.en} ${moment.en} (${x.noms.join(", ")})`)
  })
  const utensiles = ustensiles(o.textes, o.materiel)
  const brut: Brut[] = [
    { cle: "repas", ok: !manque.length, titre: msg.repas.titre(), detail: joint([msg.repas.detail(couverts.servis, couverts.total), ...(manque.length ? [msg.repas.manque(joint(manque, ", "))] : [])], " · ") },
    { cle: "budget", ok: r.paid <= o.budget, titre: msg.budget.titre(), detail: msg.budget.detail(r.paid, o.budget) },
    { cle: "duree", ok: duree <= o.duree_max, titre: msg.duree.titre(), detail: msg.duree.detail(heures(duree), heures(o.duree_max)) },
    congelateur(congelees, o.congelateur),
    { cle: "materiel", ok: true, titre: msg.materiel.titre(), detail: utensiles.length ? t(utensiles.join(", "), utensiles.join(", ")) : msg.materiel.aucun() },
    {
      cle: "allergenes",
      ok: !allergies.length,
      titre: msg.allergenes.titre(),
      detail: joint([allergies.length ? joint(allergies, " ; ") : msg.allergenes.aucun(), ...(etiquettes ? [msg.allergenes.etiquettes(etiquettes)] : []), ...(o.allergique ? [msg.allergenes.rappel()] : [])], " · "),
    },
    { cle: "equilibre", ok: !equilibre.length, titre: msg.equilibre.titre(), detail: equilibre.length ? joint(equilibre, " · ") : msg.equilibre.ok() },
  ]
  return brut.map((c) => ({ cle: c.cle, ok: c.ok, titre: c.titre[langue], detail: c.detail[langue] }))
}

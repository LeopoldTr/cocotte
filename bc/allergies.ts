import type { RecetteLue } from "./allergenes-texte.ts"
import { t } from "./messages.ts"
import type { Langue, Texte } from "./messages.ts"
import { msgAllergies as msg } from "./messages/allergies.ts"
import { ALLERGENE_EN } from "./messages/regimes.ts"
import { ecartsRecette } from "./regimes.ts"
import type { Allergene, Catalog, Personne } from "./types.ts"

// plat : la recette choisie en cause, null quand le contrôle n'a rien trouvé
export type AllergieVue = { ok: boolean; plat: string | null; titre: string; detail: string }

type Lue = RecetteLue & { id: string; nom: string }

const enCause = (r: Lue, p: Personne, a: Allergene, cat: Catalog) => ecartsRecette(r, [{ ...p, allergenes: [a] }], cat).filter((x) => x.type === "allergene")

// un ingrédient se nomme, un texte se cite avec sa place
function detail(nom: string, ecarts: ReturnType<typeof enCause>): Texte {
  const mentions = ecarts.flatMap((x) => x.mention ?? [])
  const annule = ecarts.flatMap((x) => x.annule ?? [])
  const phrase = mentions.length ? msg.nomme(nom, mentions) : msg.contient(nom, [...new Set(ecarts.map((x) => x.article))])
  const nie = annule.length ? msg.nie(annule) : t("", "")
  return t(phrase.fr + nie.fr, phrase.en + nie.en)
}

// Chaque allergie du foyer face aux recettes choisies : les plats à retirer, sinon ce que le contrôle a vraiment lu
export function allergiesDuFoyer(recettes: Lue[], personnes: Personne[], cat: Catalog, langue: Langue): AllergieVue[] {
  return personnes.flatMap((p) =>
    p.allergenes.flatMap((a): AllergieVue[] => {
      const en = ALLERGENE_EN[a]
      const titre = msg.titre(p.nom, a, en)
      const plats = recettes.flatMap((r): AllergieVue[] => {
        const ecarts = enCause(r, p, a, cat)
        return ecarts.length ? [{ ok: false, plat: r.id, titre: titre[langue], detail: detail(r.nom, ecarts)[langue] }] : []
      })
      return plats.length ? plats : [{ ok: true, plat: null, titre: titre[langue], detail: msg.aucun(a, en)[langue] }]
    }),
  )
}

import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { etapesIncoherentesT } from "../bc/autonomie.ts"
import { isoWeek } from "../bc/calendrier.ts"
import { DAY, round } from "../bc/commun.ts"
import { lookup, toUnit } from "../bc/catalogue.ts"
import { dishCo2, niveauCo2 } from "../bc/co2.ts"
import { dishCost } from "../bc/courses.ts"
import { structurerEtape } from "../bc/etapes.ts"
import { dishNutrition, horsBornes } from "../bc/nutrition.ts"
import { avisFoyer } from "../bc/avis.ts"
import type { Avis } from "../bc/avis.ts"
import { aEviterT, etiquettes } from "../bc/regimes.ts"
import { horsSaison, moisSaison, type Pays } from "../bc/saisons.ts"
import { rendre } from "../bc/messages.ts"
import { premierCreneau } from "../bc/sejours.ts"
import type { Langue, Texte } from "../bc/messages.ts"
import { vue } from "../bc/problemes.ts"
import type { Menu, Personne, Plat } from "../bc/types.ts"
import type { Dependances, Foyers } from "./contexte.ts"
import { HttpError, parse } from "./http.ts"
import type { Env, Membre } from "./http.ts"
import { long, Recette, WEEK } from "./schemas.ts"
import { memesIngredients } from "./photos.ts"
import { NON_COPIEE, VISIBLE } from "./visibles.ts"

// Recettes ramenées au catalogue, et ce qu'on en montre
export function recetteServices(deps: Foyers) {
  const { db, data, now, mangeurs } = deps
  // Les noms d'ingrédients sont ramenés aux clés du catalogue : la recette stockée est déterministe ; un inconnu est refusé.

  // la recette sans ses lignes fautives, pour contrôler le reste quand même, et ce qui ne va pas
  const ramener = (r: Recette): { recette: Recette; erreurs: Texte[]; ecartes: Recette["ingredients"] } => {
    const erreurs: Texte[] = []
    const ecartes: Recette["ingredients"] = []
    const ingredients: Recette["ingredients"] = []
    for (const [i, l] of r.ingredients.entries()) {
      const found = lookup(data.catalog, l.nom)
      if (!found) erreurs.push(http.ingredientAbsent(i, l.nom))
      else if (toUnit(l, found[1]) === null) {
        erreurs.push(http.uniteImpossible(i, l.unite, found[0]))
        ecartes.push({ nom: found[0], qte: Number.MAX_SAFE_INTEGER, unite: found[1].unite })
      } else ingredients.push({ ...l, nom: found[0] })
    }
    return { recette: { ...r, ingredients, etapes: r.etapes.map(structurerEtape) }, erreurs, ecartes }
  }

  const canonical = async (r: Recette): Promise<Recette> => {
    const { recette, erreurs } = ramener(r)
    if (erreurs.length) throw new HttpError(422, erreurs)
    return recette
  }

  // pour un rédacteur : tout ce qui ne va pas d'un coup, et la recette à passer quand même au plan à blanc ; une ligne écartée n'est reprochée qu'une fois
  const examinerRecette = (r: Recette) => {
    const { recette, erreurs, ecartes } = ramener(r)
    // une ligne écartée reste citable par les étapes, sans plafond de dose : elle n'est reprochée que pour son unité
    const etapes = etapesIncoherentesT({ ...recette, ingredients: [...recette.ingredients, ...ecartes] }, data.catalog)
    return { recette, erreurs: [...erreurs, ...etapes], ecartes: ecartes.map((l) => l.nom) }
  }

  // enregistrée, une recette se cuisine seule ; l'import ne fait qu'un brouillon que l'éditeur corrige avant de l'enregistrer
  const autonome = async (r: Recette): Promise<Recette> => {
    const contenu = await canonical(r)
    const erreurs = etapesIncoherentesT(contenu, data.catalog)
    if (erreurs.length) throw new HttpError(422, erreurs)
    return contenu
  }

  // une recette seule, servie un soir, pour son coût et sa nutrition par portion
  const asPlat = (id: string, r: Recette): Plat => ({ id, nom: r.nom, cuisine: r.cuisine, portions: r.portions, jours: [1], repas: ["soir"], frigo_jours: r.frigo_jours, congelable: r.congelable, ingredients: r.ingredients })

  const summary = (id: string, r: Recette, langue: Langue = "fr") => {
    const plat = asPlat(id, r)
    const menu: Menu = { semaine: "2000-W01", params: { portions: r.portions, plats: 1, budget: 1 }, plats: [plat] }
    const { values, missing } = dishNutrition(menu, plat, data)
    const co2 = dishCo2(menu, plat, data)
    return {
      cout_portion: round(dishCost(menu, plat, data.catalog) / r.portions, 2),
      nutrition: Object.fromEntries(Object.entries(values).map(([k, v]) => [k, round(v, 1)])),
      // ingrédients comptés 0 faute de code CIQUAL : la nutrition est un minimum
      sans_ciqual: missing,
      alertes_nutrition: horsBornes(r.nom, values, data.reference.nutrition).map((p) => vue(p, langue)),
      co2_portion: round(co2.kg, 2),
      co2_niveau: niveauCo2(co2.kg, data.reference.co2),
      // ingrédients comptés 0 faute de valeur Agribalyse : l'empreinte est un minimum
      sans_co2: co2.missing,
    }
  }

  type Ligne = { id: string; auteur: string | null; contenu: Recette; memo?: string | null; foyer_id?: string | null; photo?: boolean }
  // le mois dont le calendrier de France vaut pour le foyer, d'après son pays ; null : aucun
  const moisDuFoyer = async (m: Membre, jour = now()) => {
    const [f] = await db.query<{ pays: Pays | null }>("select reglages->>'pays' as pays from foyers where id = $1", [m.foyer_id])
    return moisSaison(jour.getUTCMonth() + 1, f.pays)
  }

  type Contexte = { langue?: Langue; notes?: { note: string }[]; dejaCuisinee?: boolean; avis?: Avis[]; votants?: string[]; mois?: number | null; personnes?: Personne[] }
  const recipeView = (row: Ligne, { langue = "fr", notes = [], dejaCuisinee = false, avis = [], votants = [], mois = null, personnes = [] }: Contexte = {}) => ({
    id: row.id,
    auteur: row.auteur,
    ...row.contenu,
    // les recettes d'avant le lot 3 ne disent pas si elles se mangent froides
    froid: row.contenu.froid ?? false,
    ...summary(row.id, row.contenu, langue),
    // les fruits et légumes qui ne sont pas de saison ce mois-ci là où vit le foyer
    hors_saison: horsSaison(row.contenu.ingredients.map((l) => l.nom), data.catalog, mois),
    etiquettes: etiquettes(row.contenu, data.catalog),
    // « Lina préfère éviter courgettes : courgette »
    a_eviter: rendre(aEviterT(row.contenu, personnes, data.catalog), langue),
    notes,
    // mémo libre du foyer, non daté, distinct des retours hebdomadaires
    memo: row.memo ?? "",
    deja_cuisinee: dejaCuisinee,
    // du catalogue partagé : la modifier en fait une copie au foyer
    catalogue: row.foyer_id === null,
    // une image d'illustration existe sous /photos/<id>.webp : l'app l'annonce comme telle
    photo: row.photo ?? false,
    avis,
    avis_foyer: avisFoyer(avis, votants),
  })

  // une recette du foyer, ou du catalogue vérifié
  const SELECT = "select r.id, a.nom as auteur, r.contenu, r.foyer_id, me.memo, exists (select 1 from photos p where p.recette_id = r.id) as photo from recettes r left join membres a on a.id = r.auteur_id left join memos me on me.recette_id = r.id and me.foyer_id = $1"

  const visibleRecipe = async (m: Membre, id: string) => {
    const [row] = z.uuid().safeParse(id).success ? await db.query<Ligne>(`${SELECT} where r.id = $2 and ${VISIBLE}`, [m.foyer_id, id]) : []
    if (!row) throw new HttpError(404, [http.recette()])
    return row
  }

  // ceux qui votent pour le match du foyer : les membres avec téléphone
  const votants = async (foyerId: string) => (await db.query<{ nom: string }>("select nom from membres where foyer_id = $1 and jeton_hash is not null", [foyerId])).map((x) => x.nom)

  // Les recettes que le foyer voit, avec ses notes et ses avis ; le catalogue sans celles que le foyer a copiées pour les modifier
  const recettesVues = async (m: Membre, ids: string[] | null = null, langue: Langue = "fr") => {
    const [cuisinees, rows, notes, avis, qui, mois, personnes] = await Promise.all([
      // déjà cuisinée : au menu validé d'une semaine passée ou en cours du foyer
      db.query("select distinct pl->>'id' as id from semaines s cross join jsonb_array_elements(s.menu->'plats') pl where s.foyer_id = $1 and s.menu is not null and s.semaine <= $2", [m.foyer_id, isoWeek(now())]),
      db.query<Ligne>(
        `${SELECT} where ${VISIBLE} and ($2::uuid[] is null or r.id = any($2))
         and ${NON_COPIEE} order by r.foyer_id nulls last, r.cree_le`,
        [m.foyer_id, ids],
      ),
      db.query("select n.recette_id, mb.nom as membre, n.semaine, n.note, n.retour from notes n join membres mb on mb.id = n.membre_id where mb.foyer_id = $1 order by n.semaine", [m.foyer_id]),
      db.query("select a.recette_id, mb.nom as membre, a.avis from avis a join membres mb on mb.id = a.membre_id where mb.foyer_id = $1 order by a.cree_le", [m.foyer_id]),
      votants(m.foyer_id),
      moisDuFoyer(m),
      mangeurs(m.foyer_id),
    ])
    const faites = new Set(cuisinees.map((r) => r.id))
    const [notesDe, avisDe] = [Map.groupBy(notes, (x) => x.recette_id), Map.groupBy(avis, (x) => x.recette_id)]
    const de = <T extends { recette_id: string }>(g: Map<string, T[]>, id: string) => (g.get(id) ?? []).map(({ recette_id, ...x }) => x)
    return rows.map((r) => recipeView(r, { langue, notes: de(notesDe, r.id) as { note: string }[], dejaCuisinee: faites.has(r.id), avis: de(avisDe, r.id) as Avis[], votants: qui, mois, personnes }))
  }

  return { canonical, autonome, examinerRecette, summary, recipeView, moisDuFoyer, visibleRecipe, recettesVues, votants }
}
export type Recettes = Dependances & ReturnType<typeof recetteServices>

export function routesRecettes(app: Hono<Env>, { db, now, canonical, foyerOf, momentDe, autonome, recipeView, moisDuFoyer, visibleRecipe, recettesVues }: Foyers & Recettes) {
  app.get("/recettes", async (c) => c.json(await recettesVues(c.get("membre"), null, c.get("langue"))))

  app.post("/recettes", async (c) => {
    const m = c.get("membre")
    const contenu = await autonome(await parse(c.req, Recette))
    const [row] = await db.query("insert into recettes (foyer_id, auteur_id, contenu) values ($1, $2, $3::text::jsonb) returning id", [m.foyer_id, m.id, JSON.stringify(contenu)])
    return c.json(recipeView({ id: row.id, auteur: m.nom, contenu }, { langue: c.get("langue"), mois: await moisDuFoyer(m) }), 201)
  })

  // la plus ancienne semaine dont le plan peut courir encore : il commence jusqu'à trois jours après son lundi
  const enCours = () => isoWeek(new Date(now().getTime() - 7 * DAY))

  app.put("/recettes/:id", async (c) => {
    const m = c.get("membre")
    const row = await visibleRecipe(m, c.req.param("id"))
    const contenu = await autonome(await parse(c.req, Recette))
    // au menu validé d'une semaine pas encore passée : courses et déroulé ne suivent qu'en revalidant, l'app le propose
    const plans = await db.query<{ semaine: string; depart: number }>("select semaine, coalesce((menu->>'depart')::int, 1) as depart from semaines where foyer_id = $1 and semaine >= $2 and menu->'plats' @> $3::text::jsonb", [
      m.foyer_id,
      enCours(),
      JSON.stringify([{ id: row.id }]),
    ])
    const { prochain } = momentDe((await foyerOf(m)).sejour, m)
    const dans_semaine = plans.some((p) => premierCreneau(p.semaine, p.depart) + 14 > prochain)
    let id = row.id
    const memePhoto = memesIngredients(row.contenu, contenu)
    if (row.foyer_id === null) id = await copier(m, row.id, contenu, memePhoto)
    else {
      await db.query("update recettes set contenu = $1::text::jsonb where id = $2", [JSON.stringify(contenu), row.id])
      if (!memePhoto) await db.query("delete from photos where recette_id = $1", [row.id])
    }
    const [vueRecette] = await recettesVues(m, [id], c.get("langue"))
    return c.json({ ...vueRecette, dans_semaine })
  })

  // Modifier une recette du catalogue en fait une copie au foyer, qui prend sa place : semaines à venir, avis des membres et mémo la suivent.
  const copier = async (m: Membre, origine: string, contenu: Recette, memePhoto: boolean) => {
    const [{ id }] = await db.query<{ id: string }>(
      "insert into recettes (foyer_id, auteur_id, contenu, origine_id) values ($1, $2, $3::text::jsonb, $4) returning id",
      [m.foyer_id, m.id, JSON.stringify(contenu), origine],
    )
    await db.query(
      "update propositions p set recette_id = $1 from semaines s where s.id = p.semaine_id and s.foyer_id = $2 and s.semaine >= $3 and p.recette_id = $4",
      [id, m.foyer_id, enCours(), origine],
    )
    // les plans validés aussi : le plat déjà cuisiné ou mangé reste le même, avec ses coches et ses minuteurs
    await db.query(
      "update semaines set menu = replace(menu::text, $2, $1)::jsonb, minuteurs = replace(minuteurs::text, $2, $1)::jsonb where foyer_id = $3 and semaine >= $4 and menu->'plats' @> $5::text::jsonb",
      [id, origine, m.foyer_id, enCours(), JSON.stringify([{ id: origine }])],
    )
    await db.query("update avis a set recette_id = $1 from membres mb where mb.id = a.membre_id and mb.foyer_id = $2 and a.recette_id = $3", [id, m.foyer_id, origine])
    await db.query("update memos set recette_id = $1 where foyer_id = $2 and recette_id = $3", [id, m.foyer_id, origine])
    await db.query("insert into illustrations (recette_id, image) select $1, image from illustrations where recette_id = $2 on conflict do nothing", [id, origine])
    if (memePhoto) await db.query("insert into photos (recette_id, grande, petite, lot) select $1, grande, petite, lot from photos where recette_id = $2 on conflict do nothing", [id, origine])
    await db.query("insert into envies (recette_id, version, scores) select $1, version, scores from envies where recette_id = $2 on conflict do nothing", [id, origine])
    return id
  }

  app.put("/recettes/:id/note", async (c) => {
    const m = c.get("membre")
    const row = await visibleRecipe(m, c.req.param("id"))
    const body = await parse(c.req, z.object({ semaine: z.string().regex(WEEK), note: z.enum(["top", "bien", "bof"]), retour: long.default("") }))
    await db.query(
      "insert into notes (recette_id, membre_id, semaine, note, retour) values ($1, $2, $3, $4, $5) on conflict (recette_id, membre_id, semaine) do update set note = excluded.note, retour = excluded.retour",
      [row.id, m.id, body.semaine, body.note, body.retour],
    )
    return c.json(body)
  })

  // le mémo du foyer sur la recette (« moins de sel », « doubler l'ail »...), non daté, à la différence des retours hebdomadaires
  app.put("/recettes/:id/memo", async (c) => {
    const m = c.get("membre")
    const row = await visibleRecipe(m, c.req.param("id"))
    const { memo } = await parse(c.req, z.object({ memo: long }))
    await db.query("insert into memos (recette_id, foyer_id, memo) values ($1, $2, $3) on conflict (recette_id, foyer_id) do update set memo = excluded.memo", [row.id, m.foyer_id, memo])
    return c.json({ memo })
  })
}

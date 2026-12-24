import type { Hono } from "hono"
import { http } from "../bc/messages/http.ts"
import { z } from "zod"
import { correspondances } from "../bc/regimes.ts"
import type { Item } from "../bc/types.ts"
import type { Dependances } from "./contexte.ts"
import { HttpError, parse, problemesZod } from "./http.ts"
import type { Env } from "./http.ts"
import { text } from "./schemas.ts"

// Le catalogue partagé et les ingrédients appris à valider
export function routesCatalogue(app: Hono<Env>, { db, data }: Dependances) {
  // un ingrédient appris n'est à valider que dans le foyer qui l'a appris
  app.get("/catalogue", async (c) => {
    const miens = new Set((await db.query<{ nom: string }>("select nom from ingredients where foyer_id = $1", [c.get("membre").foyer_id])).map((r) => r.nom))
    return c.json(
      Object.entries(data.catalog)
        .map(([nom, it]) => ({
          nom,
          alias: it.alias ?? [],
          cat: it.cat,
          unite: it.unite,
          prix: it.prix,
          rayon: it.rayon,
          placard: it.placard ?? false,
          poids_piece: it.poids_piece ?? null,
          g_par_cs: it.g_par_cs ?? null,
          kcal: (it.ciqual && data.ciqual[it.ciqual]?.kcal) ?? null,
          icone: it.icone ?? null,
          // un ingrédient appris sans allergènes connus : null, pas « aucun »
          allergenes: it.allergenes ?? (it.appris ? null : []),
          statut: (miens.has(nom) && it.statut) || null,
          candidats: miens.has(nom) ? (it.candidats ?? []).map((code) => ({ code, nom: data.ciqual[code]?.nom ?? code })) : [],
        }))
        .sort((a, b) => a.nom.localeCompare(b.nom, "fr")),
    )
  })

  // Ce qu'un « ne mange pas » ou un « préfère éviter » attrape dans le catalogue, à montrer sous le terme
  app.get("/catalogue/correspondances", (c) => {
    const terme = text.safeParse(c.req.query("terme"))
    if (!terme.success) throw new HttpError(400, problemesZod(text, c.req.query("terme"), terme.error, "terme"))
    return c.json({ terme: terme.data, articles: correspondances(terme.data, data.catalog) })
  })

  // Validation d'un ingrédient appris : on choisit l'aliment CIQUAL (ou aucun) ; les entrées vérifiées du JSON ne sont pas modifiables.
  app.put("/ingredients/:nom", async (c) => {
    const nom = c.req.param("nom")
    const body = await parse(c.req, z.object({ ciqual: z.string().max(10).nullable() }))
    const [row] = await db.query<{ item: Item }>("select item from ingredients where nom = $1 and foyer_id = $2", [nom, c.get("membre").foyer_id])
    if (!row) throw new HttpError(404, [http.ingredientAppris()])
    if (body.ciqual !== null && !data.ciqual[body.ciqual]) throw new HttpError(422, [http.alimentCiqual()])
    const { statut, candidats, ciqual, ciqual_nom, ciqual_note, ...rest } = row.item
    const item: Item = body.ciqual
      ? { ...rest, ciqual: body.ciqual, ciqual_nom: data.ciqual[body.ciqual].nom, ciqual_note: `choisi par ${c.get("membre").nom}` }
      : { ...rest, ciqual_note: `aucun aliment CIQUAL selon ${c.get("membre").nom}` }
    await db.query("update ingredients set item = $1::text::jsonb where nom = $2", [JSON.stringify(item), nom])
    data.catalog[nom] = { ...item, alias: data.catalog[nom]?.alias ?? item.alias, appris: true }
    return c.json({ nom, ...item })
  })
}

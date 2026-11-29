// ce qu'un foyer voit : ses recettes et le catalogue vérifié, sans les recettes du catalogue qu'il a copiées pour les modifier
export const VISIBLE = "(r.foyer_id = $1 or (r.foyer_id is null and exists (select 1 from catalogue_meta cm where cm.recette_id = r.id and cm.statut = 'verifiee')))"
export const NON_COPIEE = "not exists (select 1 from recettes c where c.origine_id = r.id and c.foyer_id = $1)"

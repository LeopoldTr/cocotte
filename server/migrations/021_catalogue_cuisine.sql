-- les recettes du catalogue prennent la cuisine de leur case, écrite comme dans les réglages des foyers (le modèle écrivait « Française », « Italienne »)
update recettes r set contenu = jsonb_set(r.contenu, '{cuisine}', to_jsonb(split_part(cm.cle, '/', 1)))
from catalogue_meta cm
where cm.recette_id = r.id and r.foyer_id is null and cm.cle is not null and r.contenu->>'cuisine' is distinct from split_part(cm.cle, '/', 1);

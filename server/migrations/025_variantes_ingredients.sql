-- pomme de terre, pomme et pâtes deviennent chacune deux entrées ; une recette existante est classée d'après son nom (et ses étapes si etapes)
create function pg_temp.variante(r jsonb, ancien text, etapes boolean, motif text, si text, sinon text) returns jsonb language sql as $$
  select case when r->'ingredients' @> jsonb_build_array(jsonb_build_object('nom', ancien)) then jsonb_set(r, '{ingredients}', (
    select jsonb_agg(case when l->>'nom' = ancien then jsonb_set(l, '{nom}', to_jsonb(
      case when concat_ws(' ', r->>'nom', (select string_agg(e->>'texte', ' ') from jsonb_array_elements(r->'etapes') e where etapes)) ~* motif then si else sinon end)) else l end order by i)
    from jsonb_array_elements(r->'ingredients') with ordinality as t(l, i))) else r end
$$;

update recettes set contenu = pg_temp.variante(pg_temp.variante(pg_temp.variante(contenu,
  'pomme de terre', true, '(purée|écras|parmentier|velouté|potage|soupe|gnocchi|frite|aligot|mousseline)', 'pomme de terre à chair tendre', 'pomme de terre à chair ferme'),
  'pomme', false, '(salade|\mcrue?s?\M|slaw|tartare|carpaccio|smoothie|bowl|taboulé)', 'pomme à croquer', 'pomme à cuire'),
  'pâtes', true, '(spaghetti|linguine|carbonara|bolognaise|aglio|cacio)', 'pâtes longues', 'pâtes courtes')
where contenu->'ingredients' @> '[{"nom": "pomme de terre"}]' or contenu->'ingredients' @> '[{"nom": "pomme"}]' or contenu->'ingredients' @> '[{"nom": "pâtes"}]';

update ingredient_alias set nom = 'pomme de terre à chair ferme' where nom = 'pomme de terre';
update ingredient_alias set nom = 'pomme à croquer' where nom = 'pomme';
update ingredient_alias set nom = 'pâtes courtes' where nom = 'pâtes';

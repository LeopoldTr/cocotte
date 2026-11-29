-- 025 lisait aussi les étapes : « cuillère à soupe » ou « s'écraser sous la fourchette » passaient en chair tendre ; on reclasse d'après le nom seul
create function pg_temp.renomme(r jsonb, anciens text[], nom text) returns jsonb language sql as $$
  select jsonb_set(r, '{ingredients}', (select jsonb_agg(case when l->>'nom' = any(anciens) then jsonb_set(l, '{nom}', to_jsonb(nom)) else l end order by i)
    from jsonb_array_elements(r->'ingredients') with ordinality as t(l, i)))
$$;

update recettes set contenu = pg_temp.renomme(contenu, array['pomme de terre à chair ferme', 'pomme de terre à chair tendre'],
  case when contenu->>'nom' ~* '(purée|écrasé|parmentier|velouté|potage|soupe|gnocchi|frite|aligot|mousseline|chaudrée|cutlet|kuku|trinxat)'
  then 'pomme de terre à chair tendre' else 'pomme de terre à chair ferme' end)
where cree_le < '2026-11-08 10:30:00+00'
  and (contenu->'ingredients' @> '[{"nom": "pomme de terre à chair ferme"}]' or contenu->'ingredients' @> '[{"nom": "pomme de terre à chair tendre"}]');

update recettes set contenu = pg_temp.renomme(contenu, array['pomme à croquer', 'pomme à cuire'],
  case when contenu->>'nom' ~* '(salade|\mcrue?s?\M|croquant|slaw|tartare|carpaccio|smoothie|bowl|taboulé)' then 'pomme à croquer' else 'pomme à cuire' end)
where cree_le < '2026-11-08 10:30:00+00'
  and (contenu->'ingredients' @> '[{"nom": "pomme à croquer"}]' or contenu->'ingredients' @> '[{"nom": "pomme à cuire"}]');

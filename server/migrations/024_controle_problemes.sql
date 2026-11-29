-- Le contrôle d'une recette du catalogue garde ses problèmes en objets { code, bloquante, texte } (bc/problemes.ts), plus en chaînes « [code] texte ».
-- erreurs ne contenait que les bloquantes et alertes le reste : la gravité se relit au tableau. Une chaîne sans préfixe garde tout son texte, sans code.
update catalogue_meta set controle = controle || jsonb_build_object(
  'erreurs', coalesce((
    select jsonb_agg(case when s #>> '{}' ~ '^\[[^]]+\] '
      then jsonb_build_object('code', substring(s #>> '{}' from '^\[([^]]+)\] '), 'bloquante', true, 'texte', regexp_replace(s #>> '{}', '^\[[^]]+\] ', ''))
      else jsonb_build_object('code', null, 'bloquante', true, 'texte', s #>> '{}') end order by i)
    from jsonb_array_elements(controle->'erreurs') with ordinality as x(s, i)), '[]'),
  'alertes', coalesce((
    select jsonb_agg(case when s #>> '{}' ~ '^\[[^]]+\] '
      then jsonb_build_object('code', substring(s #>> '{}' from '^\[([^]]+)\] '), 'bloquante', false, 'texte', regexp_replace(s #>> '{}', '^\[[^]]+\] ', ''))
      else jsonb_build_object('code', null, 'bloquante', false, 'texte', s #>> '{}') end order by i)
    from jsonb_array_elements(controle->'alertes') with ordinality as x(s, i)), '[]')
)
where jsonb_typeof(controle->'erreurs') = 'array' and jsonb_typeof(controle->'alertes') = 'array';

-- Plus de déroulé orchestré : une semaine planifiée reprend les étapes de ses recettes, bout à bout, dans l'ordre des plats.
update semaines s
set session_statut = 'prete',
    session_erreurs = '[]',
    menu = jsonb_set(s.menu, '{session}', coalesce((
      select jsonb_agg(jsonb_build_object('texte', e.v ->> 'texte', 'min', e.v -> 'min', 'pour', jsonb_build_array(p.v ->> 'id'), 'fait', false) order by p.i, e.i)
      from jsonb_array_elements(s.menu -> 'plats') with ordinality p(v, i)
      join recettes r on r.id::text = p.v ->> 'id'
      cross join jsonb_array_elements(coalesce(r.contenu -> 'etapes', '[]')) with ordinality e(v, i)
    ), '[]'))
where s.menu is not null
  and (s.session_statut is distinct from 'prete' or exists (select 1 from jsonb_array_elements(coalesce(s.menu -> 'session', '[]')) st(v) where st.v ? 'titre'));

alter table semaines drop column session_jeton;

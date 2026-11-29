-- choisir une recette = lui donner des portions ; plus de votes ni de grille de repas
alter table propositions add column portions integer not null default 0 check (portions >= 0);
update propositions p set portions = coalesce(
  (select (pl->>'portions')::int from semaines s, jsonb_array_elements(s.menu->'plats') pl where s.id = p.semaine_id and pl->>'id' = p.recette_id::text limit 1),
  (select case when v.avis = 'oui' then 4 else 0 end from votes v where v.proposition_id = p.id order by v.ordre desc limit 1),
  0
);
drop table votes;
alter table propositions drop column dernier_rang;
alter table semaines alter column grille set default '[]'::jsonb;
-- le déroulé est organisé en tâche de fond : son état, ses erreurs et le jeton du plan qu'il concerne
alter table semaines add column session_statut text check (session_statut in ('en_cours', 'prete', 'echec'));
alter table semaines add column session_erreurs jsonb not null default '[]';
alter table semaines add column session_jeton text;
update semaines set session_statut = 'prete' where menu is not null;
update foyers set reglages = reglages || '{"portions_semaine": 20}' where not reglages ? 'portions_semaine';

-- L'import laissait les recettes sans étapes : on les reprend du déroulé de leur semaine, préparations partagées comprises.
create temp table cible on commit drop as
with plat_recette as (
  select s.id as semaine_id, plat->>'id' as plat_id, r.id as recette_id
  from semaines s
  cross join jsonb_array_elements(coalesce(s.menu->'plats', '[]')) plat
  join propositions p on p.semaine_id = s.id
  join recettes r on r.id = p.recette_id and r.contenu->>'nom' = plat->>'nom'
)
select semaine_id, plat_id as id, recette_id from plat_recette
union
select pr.semaine_id, prep->>'id', pr.recette_id
from plat_recette pr
join semaines s on s.id = pr.semaine_id
cross join jsonb_array_elements(coalesce(s.menu->'preparations', '[]')) prep
where prep->'repartition' ? pr.plat_id;

update recettes r set contenu = jsonb_set(r.contenu, '{etapes}', e.etapes)
from (
  select recette_id, jsonb_agg(jsonb_build_object('texte', st->>'texte', 'min', (st->>'min')::numeric) order by semaine, i) as etapes
  from (
    select distinct c.recette_id, s.semaine, t.i, t.st
    from semaines s
    cross join jsonb_array_elements(coalesce(s.menu->'session', '[]')) with ordinality as t(st, i)
    join cible c on c.semaine_id = s.id and t.st->'pour' ? c.id
  ) x
  group by recette_id
) e
where e.recette_id = r.id and jsonb_array_length(coalesce(r.contenu->'etapes', '[]')) = 0;

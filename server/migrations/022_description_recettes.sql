-- Le nom portait la description, « Mercimek köftesi (boulettes lentilles corail-boulgour), laitue » : nom = avant « ( », description = le reste sans la parenthèse qui ferme.
create function separer_nom(n text) returns text[] language plpgsql immutable as $$
declare
  debut int := coalesce(position(' (' in n), 0);
  reste text;
  profondeur int := 0;
begin
  if debut = 0 then return array[n, '']; end if;
  reste := substr(n, debut + 2);
  for j in 1..length(reste) loop
    if substr(reste, j, 1) = '(' then profondeur := profondeur + 1;
    elsif substr(reste, j, 1) = ')' then
      if profondeur = 0 then return array[rtrim(substr(n, 1, debut - 1)), trim(substr(reste, 1, j - 1) || substr(reste, j + 1))]; end if;
      profondeur := profondeur - 1;
    end if;
  end loop;
  return array[rtrim(substr(n, 1, debut - 1)), trim(reste)];
end $$;

update recettes set contenu = contenu || jsonb_build_object('nom', (separer_nom(contenu->>'nom'))[1], 'description', (separer_nom(contenu->>'nom'))[2]);

-- l'anti-répétition et la cuisine retrouvent une recette par le nom de ses plats passés : ils prennent le même nom court
update semaines set menu = jsonb_set(menu, '{plats}', (
  select jsonb_agg(p || jsonb_build_object('nom', (separer_nom(p->>'nom'))[1]) order by i)
  from jsonb_array_elements(menu->'plats') with ordinality t(p, i)
))
where jsonb_typeof(menu->'plats') = 'array' and jsonb_array_length(menu->'plats') > 0;

update semaines set ecartees = (
  select jsonb_agg(e || jsonb_build_object('nom', (separer_nom(e->>'nom'))[1]) order by i)
  from jsonb_array_elements(ecartees) with ordinality t(e, i)
)
where jsonb_array_length(ecartees) > 0;

drop function separer_nom(text);

-- le matériel en texte libre devient un équipement typé : chaque libellé reconnu (sans casse, accents ni espaces) donne sa valeur, le reste est abandonné
update foyers f set reglages = (f.reglages - 'materiel') || jsonb_build_object(
  'equipement', coalesce((
    select jsonb_agg(e order by o) from (
      select e, min(o) as o from (
        select case
          when n ~ 'microonde|microwave' then 'micro_ondes'
          when n ~ 'airfryer|friteusesansair|friteuseasansair' then 'airfryer'
          when n ~ 'thermomix|monsieurcuisine|robotcuiseur|companion|cookexpert' then 'robot_cuiseur'
          when n ~ 'cookeo|cocotteminute|autocuiseur|multicuiseur|instantpot|pressurecooker|cocotteapression' then 'autocuiseur'
          when n ~ 'mijoteuse|slowcooker|crockpot' then 'mijoteuse'
          when n ~ 'robotpatissier|kitchenaid|kenwood|batteur' then 'robot_patissier'
          when n ~ 'blender' then 'blender'
          when n ~ 'mixeur|mixer' then 'mixeur'
          when n ~ 'plancha' then 'plancha'
          when n ~ 'cuiseurvapeur|vitaliseur|steamer' then 'cuiseur_vapeur'
          when n ~ '^four' then 'four'
        end as e, o
        from jsonb_array_elements_text(coalesce(f.reglages->'materiel', '[]')) with ordinality as m(x, o),
          lateral (select regexp_replace(translate(lower(m.x), 'àáâäãåçèéêëìíîïñòóôöõùúûüýÿ', 'aaaaaaceeeeiiiinooooouuuuyy'), '[^a-z]', '', 'g') as n) t
      ) c where e is not null group by e
    ) d
  ), '[]'),
  'jours_off', '[]'::jsonb,
  'jour_courses', null,
  'lieu_courses', null
);

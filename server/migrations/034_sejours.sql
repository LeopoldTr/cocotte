-- un séjour est un foyer à dates : son premier et son dernier repas, sur place ; sans dates, une maison. Annulé, il ne compte plus mais reste lisible
alter table foyers add column debut date;
alter table foyers add column debut_moment text check (debut_moment in ('midi', 'soir'));
alter table foyers add column fin date;
alter table foyers add column fin_moment text check (fin_moment in ('midi', 'soir'));
alter table foyers add column annule_le timestamptz;
alter table foyers add constraint foyers_sejour_complet check (num_nulls(debut, debut_moment, fin, fin_moment) in (0, 4));
-- la fiche de la maison que suit une fiche de séjour : son profil, jamais un accès (membres.compte), donc aussi pour un enfant sans téléphone
alter table membres add column suit uuid references membres on delete set null;
create unique index membres_foyer_suit on membres (foyer_id, suit);
create index membres_suit on membres (suit);

-- une liste copiée qui suit sa source : ce que la source retire s'en va, ce qu'elle ajoute arrive, ce que la copie a en propre reste
create function liste_suivie(copie jsonb, avant jsonb, apres jsonb) returns jsonb language sql immutable as $$
  select coalesce(jsonb_agg(x), '[]') from (
    select x from jsonb_array_elements(coalesce(copie, '[]')) x where not coalesce(avant, '[]') @> jsonb_build_array(x)
    union
    select x from jsonb_array_elements(coalesce(apres, '[]')) x
  ) l
$$;

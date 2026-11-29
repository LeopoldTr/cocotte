-- L'illustration d'une recette, peinte à sa création : en base, elle suit la recette (suppression, sauvegarde) sans volume à part.
create table illustrations (
  recette_id uuid primary key references recettes on delete cascade,
  image bytea not null,
  cree_le timestamptz not null default now()
);

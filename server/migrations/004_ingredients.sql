-- Ingrédients ajoutés à la volée par les recettes ; les 350 vérifiés restent dans data/ingredients.json.
create table ingredients (
  nom text primary key,
  item jsonb not null,
  cree_le timestamptz not null default now()
);

-- Autres noms rattachés à une entrée existante (du JSON ou de la table).
create table ingredient_alias (
  alias text primary key,
  nom text not null,
  cree_le timestamptz not null default now()
);

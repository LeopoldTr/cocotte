-- les cases de la liste de courses, partagées par le foyer ; achat : la quantité au moment de cocher
-- acheter : une ligne du placard qu'il faut acheter ; une ligne ni cochée ni à acheter est supprimée
create table courses_cochees (
  semaine_id uuid not null references semaines on delete cascade,
  nom text not null,
  achat text,
  par uuid references membres on delete set null,
  coche boolean not null default true,
  acheter boolean not null default false,
  le timestamptz not null default now(),
  primary key (semaine_id, nom)
);

-- les articles hors recettes (pain, yaourts, lessive…)
create table courses_ajouts (
  id uuid primary key default gen_random_uuid(),
  semaine_id uuid not null references semaines on delete cascade,
  nom text not null,
  par uuid references membres on delete set null,
  coche boolean not null default false,
  le timestamptz not null default now()
);

create table foyers (
  id uuid primary key default gen_random_uuid(),
  nom text not null,
  code text not null unique,
  reglages jsonb not null,
  cree_le timestamptz not null default now()
);

create table membres (
  id uuid primary key default gen_random_uuid(),
  foyer_id uuid not null references foyers on delete cascade,
  nom text not null,
  jeton_hash text not null unique,
  preferences jsonb not null default '{"exclus": [], "a_eviter": [], "aime": [], "notes": ""}',
  cree_le timestamptz not null default now()
);

create table recettes (
  id uuid primary key default gen_random_uuid(),
  foyer_id uuid not null references foyers on delete cascade,
  auteur_id uuid references membres on delete set null,
  contenu jsonb not null,
  cree_le timestamptz not null default now()
);

create table semaines (
  id uuid primary key default gen_random_uuid(),
  foyer_id uuid not null references foyers on delete cascade,
  semaine text not null,
  grille jsonb not null,
  budget double precision not null,
  menu jsonb,
  depense_reelle double precision,
  unique (foyer_id, semaine)
);

create table propositions (
  id uuid primary key default gen_random_uuid(),
  semaine_id uuid not null references semaines on delete cascade,
  recette_id uuid not null references recettes on delete cascade,
  auteur_id uuid references membres on delete set null,
  cree_le timestamptz not null default now(),
  unique (semaine_id, recette_id)
);

create table votes (
  proposition_id uuid not null references propositions on delete cascade,
  membre_id uuid not null references membres on delete cascade,
  avis text not null check (avis in ('oui', 'non')),
  commentaire text not null default '',
  primary key (proposition_id, membre_id)
);

create table notes (
  recette_id uuid not null references recettes on delete cascade,
  membre_id uuid not null references membres on delete cascade,
  semaine text not null,
  note text not null check (note in ('top', 'bien', 'bof')),
  retour text not null default '',
  primary key (recette_id, membre_id, semaine)
);

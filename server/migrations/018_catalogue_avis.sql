-- Avis d'un membre sur une recette, hors semaine : le ❤ de la fiche (aime) et, plus tard, les swipes de Découvrir (passe).
create table avis (
  recette_id uuid not null references recettes on delete cascade,
  membre_id uuid not null references membres on delete cascade,
  avis text not null check (avis in ('aime', 'passe')),
  cree_le timestamptz not null default now(),
  primary key (recette_id, membre_id)
);

-- Le catalogue partagé : une recette sans foyer, vérifiée avant d'être servie. Éditer une recette du catalogue en crée une copie au foyer (origine_id).
alter table recettes alter column foyer_id drop not null;
alter table recettes add column origine_id uuid references recettes on delete set null;
create table catalogue_meta (
  recette_id uuid primary key references recettes on delete cascade,
  statut text not null default 'brouillon' check (statut in ('brouillon', 'verifiee', 'retiree')),
  saisons int[] not null default '{}',
  equipement text[] not null default '{}',
  -- le rapport de check au moment de la vérification
  controle jsonb not null default '{}',
  -- la case du plan de constitution (cuisine, régime, saison) qui l'a produite : relancer le script ne la régénère pas
  cle text unique,
  cree_le timestamptz not null default now()
);

-- le mémo est celui d'un foyer : une recette du catalogue en porte un par foyer
create table memos (
  recette_id uuid not null references recettes on delete cascade,
  foyer_id uuid not null references foyers on delete cascade,
  memo text not null,
  primary key (recette_id, foyer_id)
);
insert into memos (recette_id, foyer_id, memo) select id, foyer_id, memo from recettes where memo <> '';
alter table recettes drop column memo;

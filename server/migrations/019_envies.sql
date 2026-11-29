-- Les envies auxquelles répond une recette, notées par Jev (une note de 0 à 1 par tag de data/envies.json) ; version : l'empreinte du vocabulaire qui les a notées.
create table envies (
  recette_id uuid primary key references recettes on delete cascade,
  version text not null,
  scores jsonb not null,
  note_le timestamptz not null default now()
);

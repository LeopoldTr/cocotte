-- le concept qui a guidé une recette du catalogue (saison, régime, ingrédients principaux, technique, envie visée) ; null pour les autres
alter table catalogue_meta add column concept jsonb;

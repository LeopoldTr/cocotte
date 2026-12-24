-- La photo générée d'une recette, à part des illustrations gouache que l'app d'avant montre encore. En base, elle suit la recette :
-- supprimée avec elle, sauvegardée avec elle. Deux tailles : la fiche, et les listes. lot : l'import qui l'a posée, pour le défaire.
create table photos (
  recette_id uuid primary key references recettes on delete cascade,
  grande bytea not null,
  petite bytea not null,
  lot text not null,
  cree_le timestamptz not null default now()
);
-- du WebP, déjà compressé : la base n'essaie pas de le recompresser
alter table photos alter column grande set storage external, alter column petite set storage external;

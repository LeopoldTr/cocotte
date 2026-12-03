-- les recettes que l'assistant d'un membre a fait vérifier pour une semaine : il ne renvoie ensuite que celles qu'il corrige, et les ajoute sans les renvoyer
create table brouillons (
  membre_id uuid not null references membres on delete cascade,
  semaine text not null,
  recettes jsonb not null default '[]',
  primary key (membre_id, semaine)
);

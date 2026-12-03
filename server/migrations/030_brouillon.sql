-- les recettes qu'un assistant a fait vérifier pour la semaine : il ne renvoie ensuite que celles qu'il corrige, et les ajoute sans les renvoyer
alter table semaines add column brouillon jsonb not null default '[]';

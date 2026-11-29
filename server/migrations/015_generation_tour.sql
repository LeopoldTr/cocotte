-- la tentative en cours (0-indexée, TOURS au total) : l'app affiche une étape réelle plutôt qu'une attente aveugle
alter table semaines add column generation_tour int;

-- une recette choisie peut être cuisinée le soir d'un jour de la semaine (1 lundi … 7 dimanche) au lieu de la session ; null : la session
alter table propositions add column jour_cuisson smallint check (jour_cuisson between 1 and 7);

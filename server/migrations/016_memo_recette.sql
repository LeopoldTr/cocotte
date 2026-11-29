-- Mémo libre du foyer sur une recette (façon Cookidoo « Ma note ») : non daté, à la différence des retours hebdomadaires de la table notes.
alter table recettes add column memo text not null default '';

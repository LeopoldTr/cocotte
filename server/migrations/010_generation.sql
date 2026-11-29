-- les idées se préparent en tâche de fond, comme le déroulé ; les idées écartées et leur raison nourrissent les prompts suivants
alter table semaines add column generation_statut text check (generation_statut in ('en_cours', 'prete', 'echec'));
alter table semaines add column generation_erreurs jsonb not null default '[]';
alter table semaines add column generation_debut timestamptz;
alter table semaines add column ecartees jsonb not null default '[]';

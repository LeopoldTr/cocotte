-- minuteurs de la session, partagés entre les cuisiniers : { id, nom, fin (ISO), par }
alter table semaines add column minuteurs jsonb not null default '[]';

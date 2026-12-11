-- une même personne dans plusieurs foyers : ses fiches partagent un compte, qui ouvre ses autres foyers à son téléphone
alter table membres add column compte uuid;
create unique index membres_foyer_compte on membres (foyer_id, compte);

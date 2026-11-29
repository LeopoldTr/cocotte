-- le dernier avis décide du statut d'une proposition
alter table votes add column ordre bigserial;

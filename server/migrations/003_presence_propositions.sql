-- membres présents à une proposition : par rang d'arrivée, now() n'a que la milliseconde sous PGlite
alter table propositions add column dernier_rang bigint;
update propositions p set dernier_rang = (
  select max(mb.rang) from membres mb join semaines s on s.foyer_id = mb.foyer_id where s.id = p.semaine_id and mb.cree_le <= p.cree_le
);

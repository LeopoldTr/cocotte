-- ordre d'arrivée strict : deux membres créés dans la même milliseconde gardent un ordre
alter table membres add column rang bigint generated always as identity;

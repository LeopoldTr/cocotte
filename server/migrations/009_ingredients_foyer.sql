-- un ingrédient appris se valide dans le foyer qui l'a appris ; ceux déjà appris reviennent au foyer le plus ancien
alter table ingredients add column foyer_id uuid references foyers on delete set null;
update ingredients set foyer_id = (select id from foyers order by cree_le, id limit 1);

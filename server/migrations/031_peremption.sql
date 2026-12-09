-- la date prévue des courses (null : le jour même) ; la date de péremption lue sur l'emballage d'un article coché
alter table semaines add column date_courses date;
alter table courses_cochees add column peremption date;

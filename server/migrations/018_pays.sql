-- le pays du foyer, pour les produits de saison : pas encore dit
update foyers set reglages = reglages || '{"pays": null}'::jsonb;

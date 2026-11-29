-- Un rayon appris hors de la liste de bc/types.ts (RAYONS) passe en Épicerie : itemErrors le refuse désormais
update ingredients set item = jsonb_set(item, '{rayon}', '"Épicerie"')
where item ? 'rayon' and item->>'rayon' not in ('Fruits et légumes', 'Boulangerie', 'Boucherie', 'Poissonnerie', 'Crèmerie', 'Frais', 'Épicerie', 'Épicerie du monde', 'Épices', 'Surgelés');

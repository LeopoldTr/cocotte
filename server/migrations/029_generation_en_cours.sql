-- plus rien ne lance de génération : une semaine restée en_cours afficherait « Idées en préparation » pour toujours aux anciennes versions de l'app
update semaines set generation_statut = null where generation_statut = 'en_cours';

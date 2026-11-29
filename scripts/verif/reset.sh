#!/bin/sh
# Repart d'un foyer vide sans tout relancer : base jetable vidée, données de l'app effacées sur l'AVD jetable.
. "$(dirname "$0")/commun.sh"
emulateur_verif
tables=$(docker exec "$PG" psql -U postgres -d batch -Atc "select string_agg(tablename, ', ') from pg_tables where schemaname = 'public' and tablename <> 'migrations'")
docker exec "$PG" psql -U postgres -d batch -qc "truncate $tables restart identity cascade" || echec "truncate impossible"
DATABASE_URL=$DATABASE_URL node scripts/verif/catalogue-factice.ts || echec "catalogue factice non ressemé"
"$ADB" -s "$SERIAL" shell pm clear "$PAQUET" > /dev/null
dire "base vidée ($tables), catalogue ressemé et app effacée sur $SERIAL"

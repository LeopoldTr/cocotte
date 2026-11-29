#!/bin/sh
# Le gate Flutter de la CI (app.yml), rejoué en local dans Docker : Falcon bloque Dart sur ce Mac
set -e
# en Europe/Paris, comme le foyer : les calculs de dates croisent le changement d'heure
# les traductions générées sont gitignorées : un checkout neuf les produit avant l'analyse
gate='flutter gen-l10n && flutter analyze && TZ=Europe/Paris flutter test --exclude-tags shots'
racine=$(pwd)

if [ -n "$CI" ]; then cd app && sh -c "$gate"; exit; fi

# le conteneur chaud monté sur ce worktree s'il tourne, sinon un conteneur jetable (plus lent)
for c in $(docker ps -q); do
  if docker inspect "$c" --format '{{range .Mounts}}{{.Source}}={{.Destination}} {{end}}' | grep -q "$racine=/work "; then
    exec docker exec "$c" sh -c "cd /work/app && $gate"
  fi
done
exec docker run --rm --platform linux/amd64 -v "$racine:/work" -w /work/app -v flutter-pub-amd64:/root/.pub-cache flutter-local-amd64:3.47.5 sh -c "$gate"

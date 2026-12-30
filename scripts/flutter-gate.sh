#!/bin/sh
# Le gate Flutter de la CI (app.yml), rejoué en local dans Docker : Falcon bloque Dart sur ce Mac
set -e
racine=$(pwd)
# Un conteneur arrêté ou un flutter test tué peuvent rendre 0 : le code de retour ne suffit pas.
# Vert veut dire que le rapport des tests va jusqu'à son dernier événement, réussi, et que le témoin posé après lui existe ici.
temoin="app/build/gate-$$-$(date +%s)"
rapport="$temoin.json"
mkdir -p app/build
trap 'rm -f "$racine/$temoin" "$racine/$rapport"' EXIT
# en Europe/Paris, comme le foyer : les calculs de dates croisent le changement d'heure
# en CI, trois fichiers à la fois : chacun prend environ 400 Mo sur les 6 Go que les runners se partagent
# les traductions générées sont gitignorées : un checkout neuf les produit avant l'analyse
gate="cd app && flutter gen-l10n && flutter analyze && TZ=Europe/Paris flutter test ${CI:+--concurrency=3} --exclude-tags shots --file-reporter json:../$rapport \
  && tail -n 1 ../$rapport | grep '\"type\":\"done\"' | grep -q '\"success\":true' && touch ../$temoin"

lancer() {
  "$@" || return 1
  [ -f "$racine/$temoin" ] && return 0
  echo "gate Flutter interrompu : les tests ne sont pas allés au bout, rien n'est vérifié" >&2
  return 1
}

if [ -n "$CI" ]; then lancer sh -c "$gate"; exit; fi

# le conteneur chaud monté sur ce worktree s'il tourne, sinon un conteneur jetable (plus lent)
for c in $(docker ps -q); do
  if docker inspect "$c" --format '{{range .Mounts}}{{.Source}}={{.Destination}} {{end}}' | grep -q "$racine=/work "; then
    lancer docker exec -w /work "$c" sh -c "$gate"
    exit
  fi
done
lancer docker run --rm --platform linux/amd64 -v "$racine:/work" -w /work -v flutter-pub-amd64:/root/.pub-cache flutter-local-amd64:3.47.5 sh -c "$gate"

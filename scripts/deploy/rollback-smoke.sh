#!/usr/bin/env bash
# Preuve hors prod de deploy.sh : une pile jetable (Postgres en RAM, l'image de ce dépôt) et des images cassées exprès.
# Ne crée et ne supprime que ce qui porte son nom. `sh scripts/deploy/rollback-smoke.sh`, ~5 min.
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"
set -euo pipefail
cd "$(dirname "$0")/../.."
export CONTAINER=cocotte-smoke-$$ SMOKE_PORT=${SMOKE_PORT:-3911}
repo=$CONTAINER
base=http://127.0.0.1:$SMOKE_PORT
dir=$(mktemp -d)

cleanup() {
  docker rm -f "$CONTAINER" "$CONTAINER-db" >/dev/null 2>&1 || true
  docker network rm "$CONTAINER" >/dev/null 2>&1 || true
  docker images --format '{{.Repository}}:{{.Tag}}' "$repo" | xargs -n1 docker rmi >/dev/null 2>&1 || true
  rm -rf "$dir"
}
trap cleanup EXIT
fail() { echo "ÉCHEC : $*" >&2; exit 1; }
sql() { docker exec "$CONTAINER-db" psql -U postgres -tAc "$1"; }
running() { docker inspect -f '{{.Image}}' "$CONTAINER"; }
id_of() { docker image inspect -f '{{.Id}}' "$1"; }
deploy() { # deploy <tag> : le journal dans $dir/out, le code de sortie rendu
  local code=0
  DIR=$dir IMAGE=$repo:$1 HEALTH_URL=$base/pret PULL=never WAIT=60 TRIES=5 \
    bash scripts/deploy/deploy.sh scripts/deploy/compose.smoke.yml >"$dir/out" 2>&1 || code=$?
  grep -E '::error|^déployé|^journal' "$dir/out" || true
  return $code
}
image() { docker build -q -t "$repo:$1" - >/dev/null; } # image <tag> < Dockerfile

docker build -q -t "$repo:bonne" . >/dev/null
docker network create "$CONTAINER" >/dev/null
docker run -d --name "$CONTAINER-db" --network "$CONTAINER" -e POSTGRES_PASSWORD=pw --tmpfs /var/lib/postgresql/data postgres:17-alpine >/dev/null
# -h : le Postgres d'initialisation n'écoute que le socket
for _ in $(seq 30); do docker exec "$CONTAINER-db" pg_isready -q -h 127.0.0.1 && break; sleep 1; done

# migre (une migration de plus) puis meurt
dockerfile_plante=$(cat <<DOCKERFILE
FROM $repo:bonne
USER root
RUN echo 'create table smoke_neuve (id int);' > server/migrations/999_smoke.sql
USER node
CMD ["node", "-e", "import('./server/db.ts').then(async (m) => { await m.migrate(m.postgresDb(process.env.DATABASE_URL)); process.exit(1) })"]
DOCKERFILE
)
image plante <<<"$dockerfile_plante"
echo "--- 1. image cassée sans précédente"
! deploy plante || fail "le déploiement cassé a réussi"
grep -q "Rollback impossible" "$dir/out" || fail "raison absente"
sql "drop table smoke_neuve; delete from migrations where nom = '999_smoke.sql'" >/dev/null
docker rm -f "$CONTAINER" >/dev/null

echo "--- 2. bonne image"
deploy bonne || fail "la bonne image n'est pas déployée"
# après : un déploiement réussi retire les autres tags du dépôt
image plante <<<"$dockerfile_plante"
# vivant pour Docker (/sante répond) mais pas prêt : seule la sonde du déploiement le voit
image muette <<DOCKERFILE
FROM $repo:bonne
CMD ["node", "-e", "require('http').createServer((q, r) => { r.statusCode = q.url === '/sante' ? 200 : 503; r.end() }).listen(3000)"]
DOCKERFILE

echo "--- 3. base figée"
docker pause "$CONTAINER-db" >/dev/null
answer=$(curl -sS --max-time 10 -w ' HTTP %{http_code} en %{time_total}s' "$base/pret")
docker unpause "$CONTAINER-db" >/dev/null
echo "$answer"
[[ $answer == '{"ok":false} HTTP 503 '* ]] || fail "/pret ne voit pas la base figée"

for expected in "plante:n'a pas démarré" "muette:HTTP 503"; do
  broken=${expected%%:*}
  echo "--- 4. image « $broken »"
  ! deploy "$broken" || fail "le déploiement cassé a réussi"
  grep -q "Rolled back.*${expected#*:}" "$dir/out" || { cat "$dir/out"; fail "pas de retour arrière"; }
  [ "$(running)" = "$(id_of "$repo:bonne")" ] || fail "ce n'est pas l'image précédente qui tourne"
done

echo "--- 5. l'ancienne image sur la base plus récente"
[ "$(sql "select count(*) from migrations where nom = '999_smoke.sql'")" = 1 ] || fail "la migration n'est pas restée"
token=$(curl -fsS "$base/foyers" -H 'content-type: application/json' -d '{"nom":"Smoke","membre":"Alex"}' | sed -E 's/.*"jeton":"([^"]+)".*/\1/')
curl -fsS "$base/semaines/2030-W10" -H "authorization: Bearer $token" >/dev/null || fail "l'API ne sert pas la semaine"
echo "OK : foyer créé et semaine lue avec la migration 999 appliquée"

# en dernier : la base est en RAM, l'arrêter la vide
echo "--- 6. base arrêtée"
docker stop "$CONTAINER-db" >/dev/null
sleep 100 # trois sondes du HEALTHCHECK : assez pour qu'il déclare le conteneur `unhealthy` s'il dépendait de la base
health=$(docker inspect -f '{{.State.Health.Status}}' "$CONTAINER")
status() { curl -sS --max-time 10 -o /dev/null -w '%{http_code}' "$base$1"; }
answers="conteneur $health, /sante $(status /sante), /confidentialite $(status /confidentialite), /reference $(status /reference), /pret $(status /pret)"
echo "$answers"
[ "$answers" = "conteneur healthy, /sante 200, /confidentialite 200, /reference 200, /pret 503" ] || fail "le site ne tient pas sans la base"

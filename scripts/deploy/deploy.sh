#!/usr/bin/env bash
# `deploy.sh <modèle compose>` : démarre $IMAGE dans $DIR et vérifie $HEALTH_URL. Si elle ne démarre pas ou ne sert pas,
# l'image précédente revient, est revérifiée, et le script sort en 1 avec la raison : le run reste rouge.
# - La précédente est celle que le conteneur faisait tourner avant (sauf s'il était `unhealthy`), taguée `<repo>:previous`.
# - Les migrations ne sont jamais annulées. migrate() ignore celles qu'il ne connaît pas : l'ancienne image démarre sur
#   une base plus récente, et y fonctionne tant que les migrations ne font qu'ajouter.
# - Le retour arrière rend le modèle du dernier déploiement réussi : c'est peut-être le nouveau qui casse.
# Prouvé hors prod par rollback-smoke.sh.
set -euo pipefail
template=${1:?usage: deploy.sh <modèle compose>}
: "${DIR:?}" "${IMAGE:?}" "${HEALTH_URL:?}"
container=${CONTAINER:-batch-cooking}
repo=${IMAGE%:*}
previous=$repo:previous
deployed=$DIR/compose.deployed.yml

up() { # up <modèle> <image>
  # || return : appelée dans un `if`, un sed raté ne l'arrêterait pas et l'ancien fichier repartirait comme nouveau
  sed "s|@IMAGE@|$2|g" "$1" >"$DIR/docker-compose.yml" || return 1
  (cd "$DIR" && docker compose up -d --force-recreate --wait --wait-timeout "${WAIT:-90}")
}

probe() { # rien si l'API sert, sinon la dernière réponse ; `probe ancienne` accepte une image d'avant /pret (401 ou 404), si /sante répond
  local answer= _
  for _ in $(seq "${TRIES:-20}"); do
    answer=$(curl -sS --max-time 5 -w ' HTTP %{http_code}' "$HEALTH_URL" 2>&1) && [ "$answer" = '{"ok":true} HTTP 200' ] && return 0
    [[ ${1:-} = ancienne && $answer =~ HTTP\ 40[14]$ ]] && curl -fsS -o /dev/null --max-time 5 "${HEALTH_URL%/pret}/sante" 2>/dev/null && return 0
    sleep 3
  done
  echo "$HEALTH_URL répond : ${answer:0:200}"
  return 1
}

# avant de toucher à quoi que ce soit : une image introuvable laisse la prod telle quelle
[ "${PULL:-always}" = never ] || docker pull -q "$IMAGE"
if state=$(docker inspect -f '{{.Image}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "$container" 2>/dev/null); then
  read -r image health <<<"$state"
  [ "$health" = unhealthy ] || docker tag "$image" "$previous"
fi

why=
if ! up "$template" "$IMAGE"; then
  why="le nouveau conteneur n'a pas démarré"
elif ! why=$(probe); then
  :
else
  cp "$template" "$deployed"
  # chaque déploiement laisse un tag : on ne garde que celui qui tourne et le précédent
  docker images --format '{{.Repository}}:{{.Tag}}' "$repo" | while read -r tag; do
    [ "$tag" = "$IMAGE" ] || [ "$tag" = "$previous" ] || docker rmi "$tag" >/dev/null 2>&1 || true
  done
  echo "déployé : $IMAGE"
  exit 0
fi

echo "::error title=Deploy failed::$why"
# dans un fichier du serveur, pas dans le journal Actions : le dépôt est public et ces lignes viennent de la prod
docker logs --tail 200 "$container" >"$DIR/deploy-failed.log" 2>&1 || true
echo "journal du conteneur fautif : $DIR/deploy-failed.log"
if ! docker image inspect "$previous" >/dev/null 2>&1; then
  echo "::error title=Rollback impossible::aucune image précédente ; le déploiement a échoué : $why"
  exit 1
fi
[ -f "$deployed" ] || cp "$template" "$deployed"
if ! up "$deployed" "$previous"; then
  echo "::error title=Rollback failed::l'image précédente ne démarre pas non plus ; le déploiement avait échoué : $why"
elif ! again=$(probe ancienne); then
  echo "::error title=Rollback failed::l'image précédente est revenue mais ne sert pas ($again) ; le déploiement avait échoué : $why"
else
  echo "::error title=Rolled back::l'image précédente est revenue et sert ; le déploiement a échoué : $why"
fi
exit 1

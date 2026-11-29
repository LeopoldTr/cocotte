#!/bin/sh
# Chaque prérequis du skill verifier-app, avec la commande qui le corrige. Code 1 si un point bloque.
. "$(dirname "$0")/commun.sh"
ko=0
echo "ok = prêt · KO = bloquant, à corriger · !! = avertissement, non bloquant"
ok() { printf '  ok    %s\n' "$1"; }
manque() { printf '  \033[31mKO\033[0m    %s\n        → %s\n' "$1" "$2"; ko=1; }
attention() { printf '  \033[33m!!\033[0m    %s\n        → %s\n' "$1" "$2"; }

docker info > /dev/null 2>&1 && ok "docker" || manque "docker ne répond pas" "colima start"
if docker info > /dev/null 2>&1; then
  libre=$(colima ssh -- df -k /mnt/lima-colima 2>/dev/null | awk 'NR==2 {print int($4 / 1048576)}')
  [ "${libre:-99}" -ge 8 ] && ok "disque Docker : ${libre:-?} Go libres" || manque "disque Docker : ${libre} Go libres (8 requis)" "docker system df, puis demande à l'utilisateur quoi purger (volumes anonymes : docker volume prune)"
  docker image inspect "$IMAGE_FLUTTER" > /dev/null 2>&1 && ok "image $IMAGE_FLUTTER" ||
    manque "image $IMAGE_FLUTTER absente" "docker build --platform linux/amd64 -t $IMAGE_FLUTTER - <<< \$'FROM ghcr.io/cirruslabs/flutter:stable\nRUN cd \$FLUTTER_HOME && git fetch --tags && git checkout 3.47.5 && flutter --version'"
  docker image inspect postgres:17-alpine > /dev/null 2>&1 && ok "image postgres:17-alpine" || manque "image postgres:17-alpine absente" "docker pull postgres:17-alpine"
fi
mac=$(df -k "$HOME" | awk 'NR==2 {print int($4 / 1048576)}')
[ "$mac" -ge 10 ] && ok "disque du Mac : $mac Go libres" || manque "disque du Mac : $mac Go libres (10 requis : un AVD neuf en prend 3 à 6)" "libère de la place (~/Library/Caches, AVD inutiles dans ~/.android/avd) après accord de l'utilisateur"

node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 24 ? 0 : 1)' 2>/dev/null && ok "node $(node -v)" || manque "node ≥ 24 requis" "nvm install 24"
(cd "$RACINE" && node -e 'import("postgres").then(() => import("hono"))' 2> /dev/null) && ok "dépendances npm" || manque "dépendances npm absentes" "npm install (dans $RACINE)"
command -v java > /dev/null 2>&1 && ok "java" || manque "java absent (maestro et avdmanager)" "export PATH=\"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin:\$PATH\""
[ -x "$MAESTRO" ] && ok "maestro" || manque "maestro absent" "curl -fsSL https://get.maestro.mobile.dev | bash"
command -v agent-device > /dev/null 2>&1 && ok "agent-device (exploration seulement)" || attention "agent-device absent : seul l'exploration d'écran en a besoin" "à installer par l'utilisateur : npm install -g agent-device@latest"
[ -x "$ADB" ] && ok "adb" || manque "adb absent ($ADB)" "Android Studio → SDK Manager → Android SDK Platform-Tools"
[ -x "$EMULATOR" ] && ok "emulator" || manque "emulator absent ($EMULATOR)" "Android Studio → SDK Manager → Android Emulator"
[ -x "$AVDMANAGER" ] && ok "avdmanager" || manque "avdmanager absent ($AVDMANAGER)" "Android Studio → SDK Manager → Android SDK Command-line Tools (latest)"
[ -d "$SDK/$(echo "$IMAGE_SYSTEME" | tr ';' '/')" ] && ok "image système android-36.1" || manque "image système absente" "\"$SDKMANAGER\" \"$IMAGE_SYSTEME\""

# les AVD jetables survivent à cleanup.sh (instantané chaud) : un par worktree, 3 à 6 Go chacun
if [ -x "$EMULATOR" ]; then
  gardes=$("$EMULATOR" -list-avds 2>/dev/null | grep -c '^verif-bc-')
  go=$(du -sk "${ANDROID_AVD_HOME:-$HOME/.android/avd}"/verif-bc-*.avd 2>/dev/null | awk '{s += $1} END {print int(s / 1048576)}')
  [ "$gardes" -le 4 ] && ok "$gardes AVD verif-bc-* gardés ($go Go)" ||
    attention "$gardes AVD verif-bc-* gardés ($go Go)" "scripts/verif/cleanup.sh --tout dans les worktrees finis ; pour un worktree déjà supprimé : \"$AVDMANAGER\" delete avd -n <nom> (emulator -list-avds)"
  [ "$(head -1 "$INSTANTANE" 2>/dev/null)" = "$(empreinte)" ] &&
    ok "instantané propre de $AVD : launch.sh restaure en quelques secondes" ||
    attention "pas d'instantané valable pour $AVD" "rien à faire : le prochain launch.sh démarre à froid (≈ 1 min de plus) et le prend"
fi

# un état laissé par un Launch précédent : réutilisé tel quel, ou à nettoyer
if [ -n "$PORT" ] && ! api_vivante; then attention "etat.env cite l'API sur $PORT mais elle ne répond pas" "scripts/verif/launch.sh la relance (ou scripts/verif/cleanup.sh)"; fi
lsof -nP -iTCP:3100 -sTCP:LISTEN > /dev/null 2>&1 && attention "le port 3100 est pris (watch-orca) : l'émulateur y joindrait autre chose" "rien à faire, launch.sh prend un port ≥ 3150"

[ $ko -eq 0 ] && dire "tout est prêt : scripts/verif/launch.sh" || echec "corrige les points KO ci-dessus puis relance scripts/verif/doctor.sh"

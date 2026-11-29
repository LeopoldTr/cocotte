#!/bin/sh
# Partagé par les scripts du skill verifier-app : chemins, état du worktree (.verif/etat.env), ports libres.
RACINE=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
SLUG=$(basename "$RACINE" | tr -c 'a-zA-Z0-9\n' '-')
VERIF="$RACINE/.verif"
ETAT="$VERIF/etat.env"
SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}
ADB="$SDK/platform-tools/adb"
EMULATOR="$SDK/emulator/emulator"
AVDMANAGER="$SDK/cmdline-tools/latest/bin/avdmanager"
SDKMANAGER="$SDK/cmdline-tools/latest/bin/sdkmanager"
MAESTRO="$HOME/.maestro/bin/maestro"
IMAGE_SYSTEME="system-images;android-36.1;google_apis_playstore;arm64-v8a"
IMAGE_FLUTTER="flutter-local-amd64:3.47.5"
AVD="verif-bc-$SLUG"
PG="bc-verif-$SLUG"
PAQUET="dev.tripot.batch_cooking"
mkdir -p "$VERIF"
# shellcheck disable=SC1090
[ -f "$ETAT" ] && . "$ETAT"
# VERIF_INSTANCE=2 : un émulateur de plus sur la base, l'API et l'APK de l'instance principale (passes en parallèle)
if [ -n "$VERIF_INSTANCE" ]; then
  AVD="$AVD-$VERIF_INSTANCE"
  ETAT="$VERIF/etat-$VERIF_INSTANCE.env"
  # shellcheck disable=SC1090
  [ -f "$ETAT" ] && . "$ETAT"
fi
APK="$RACINE/app/build/app/outputs/flutter-apk/app-debug.apk"
# l'empreinte image système + émulateur, puis celle de l'APK, de l'instantané « propre » de l'AVD (écrit par launch.sh)
INSTANTANE="${ANDROID_AVD_HOME:-$HOME/.android/avd}/$AVD.avd/verif-instantane"
# un instantané ne vaut que pour l'image système et l'émulateur qui l'ont pris
# la langue de l'app de vérification, figée à la compilation (--dart-define=LOCALE) : le téléphone de chacun suit sa langue, mais les flux Maestro lisent du français
LANGUE_APP="${VERIF_LANGUE:-fr}"
empreinte() { cat "$SDK/$(echo "$IMAGE_SYSTEME" | tr ';' '/')/source.properties" "$SDK/emulator/source.properties" 2>/dev/null | cksum | cut -d' ' -f1; }

dire() { printf '\033[1m[verif]\033[0m %s\n' "$*"; }
echec() { printf '\033[31m[verif] %s\033[0m\n' "$*" >&2; exit 1; }

# une clé de .verif/etat.env, réécrite à chaque changement
noter() {
  touch "$ETAT"
  grep -v "^$1=" "$ETAT" > "$ETAT.tmp" || true
  echo "$1=$2" >> "$ETAT.tmp"
  mv "$ETAT.tmp" "$ETAT"
  eval "$1=\$2"
}

port_libre() {
  p=$1
  while lsof -nP -iTCP:"$p" -sTCP:LISTEN > /dev/null 2>&1; do p=$((p + ${2:-1})); done
  echo "$p"
}

# l'AVD qui tourne derrière une série ; vide si l'émulateur ne répond pas
avd_de() { "$ADB" -s "$1" emu avd name 2>/dev/null | head -1 | tr -d '\r'; }

# le garde-fou de tout ce qui touche l'émulateur : jamais celui du vrai foyer
emulateur_verif() {
  [ -n "$SERIAL" ] || echec "aucun émulateur lancé : lance scripts/verif/launch.sh"
  [ "$(avd_de "$SERIAL")" = "$AVD" ] || echec "$SERIAL n'est pas l'AVD jetable $AVD : relance scripts/verif/launch.sh (jamais l'émulateur du vrai foyer)"
}

# remet l'AVD dans l'état de son instantané : APK installé, données de l'app vides (≈ 2 s)
restaurer() { "$ADB" -s "${1:-$SERIAL}" emu avd snapshot load propre | grep -q OK || echec "restauration de l'instantané propre impossible : relance scripts/verif/launch.sh"; }

api_vivante() { [ -n "$PORT" ] && curl -sf "http://127.0.0.1:$PORT/sante" > /dev/null 2>&1; }

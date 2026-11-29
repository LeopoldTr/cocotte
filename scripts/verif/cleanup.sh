#!/bin/sh
# Arrête ce que launch.sh a lancé ; ce qui rend le passage suivant chaud reste, les preuves (.verif/preuves) aussi.
# scripts/verif/cleanup.sh          garde l'AVD verif-bc-<worktree>, son instantané et le conteneur Flutter (Gradle chaud)
# scripts/verif/cleanup.sh --tout   les supprime aussi (à faire quand le worktree est fini)
. "$(dirname "$0")/commun.sh"
TOUT=0
[ "$1" = "--tout" ] && TOUT=1
if [ -f "$ETAT" ]; then
  # une instance secondaire ne rend que son émulateur : la base et l'API restent à l'instance principale
  if [ -z "$VERIF_INSTANCE" ]; then
    [ -n "$API_PID" ] && kill "$API_PID" 2>/dev/null && dire "API arrêtée"
    docker rm -f "$PG" > /dev/null 2>&1 && dire "Postgres $PG supprimé"
  fi
  if [ -n "$SERIAL" ] && [ "$(avd_de "$SERIAL")" = "$AVD" ]; then
    "$ADB" -s "$SERIAL" emu kill > /dev/null 2>&1
    i=0; while "$ADB" devices | grep -q "^$SERIAL"; do i=$((i + 1)); [ $i -lt 30 ] || break; sleep 1; done
    dire "émulateur $SERIAL arrêté"
  fi
  [ -n "$EMU_PID" ] && kill "$EMU_PID" 2>/dev/null
  rm -f "$ETAT"
fi
if [ $TOUT -eq 1 ]; then
  "$AVDMANAGER" -s delete avd -n "$AVD" > /dev/null 2>&1 && dire "AVD $AVD et son instantané supprimés"
  [ -z "$VERIF_INSTANCE" ] && docker rm -f "flutter-apk-$SLUG" > /dev/null 2>&1 && dire "conteneur flutter-apk-$SLUG supprimé"
else
  "$EMULATOR" -list-avds | grep -qx "$AVD" && dire "AVD $AVD gardé avec son instantané (--tout pour le supprimer)"
  # Gradle chaud : un APK à refaire prend ≈ 35 s au lieu de ≈ 2 min 30 dans un conteneur neuf
  [ -z "$VERIF_INSTANCE" ] && docker ps -q --filter name="^flutter-apk-$SLUG\$" | grep -q . && dire "conteneur flutter-apk-$SLUG gardé (--tout pour le supprimer)"
fi
# le second émulateur de drive.sh --shards 2
[ -z "$VERIF_INSTANCE" ] && "$EMULATOR" -list-avds | grep -qx "$AVD-2" && VERIF_INSTANCE=2 sh "$0" "$@" | grep -v "preuves gardées"
dire "nettoyé ; preuves gardées dans .verif/preuves"

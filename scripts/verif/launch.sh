#!/bin/sh
# Base jetable + API locale + AVD jetable restauré depuis son instantané propre + APK debug installé. Idempotent : ne refait que ce qui manque.
# scripts/verif/launch.sh   Postgres, API (catalogue factice semé), AVD et APK jetables
set -e
. "$(dirname "$0")/commun.sh"
cd "$RACINE"

# 1. Postgres jetable, en mémoire (tmpfs) : rien sur le disque Docker
if [ "$(docker inspect -f '{{.State.Running}}' "$PG" 2>/dev/null)" != "true" ]; then
  docker rm -f "$PG" > /dev/null 2>&1 || true
  noter PGPORT "$(port_libre 55450)"
  docker run -d --name "$PG" --label verif-bc="$SLUG" --tmpfs /var/lib/postgresql/data -e POSTGRES_PASSWORD=bc -e POSTGRES_DB=batch -p "127.0.0.1:$PGPORT:5432" postgres:17-alpine > /dev/null
  dire "Postgres $PG sur le port $PGPORT"
fi
i=0
until docker exec "$PG" pg_isready -U postgres -d batch -q 2>/dev/null; do i=$((i + 1)); [ $i -lt 60 ] || echec "Postgres ne démarre pas : docker logs $PG"; sleep 1; done
noter DATABASE_URL "postgres://postgres:bc@127.0.0.1:$PGPORT/batch"

# 2. API locale
if ! api_vivante; then
  [ -n "$API_PID" ] && kill "$API_PID" 2>/dev/null && sleep 1
  noter PORT "$(port_libre 3150)"
  DATABASE_URL=$DATABASE_URL PORT=$PORT nohup node scripts/verif/api.ts >> "$VERIF/api.log" 2>&1 &
  # $! est node lui-même (pas de sous-shell) : cleanup.sh l'arrête vraiment
  noter API_PID $!
  i=0
  until api_vivante; do i=$((i + 1)); [ $i -lt 30 ] || echec "l'API ne répond pas sur $PORT : tail $VERIF/api.log"; sleep 1; done
  dire "API sur le port $PORT (journal : .verif/api.log)"
fi

# 3. AVD jetable : un démarrage à froid le prépare, puis son instantané « propre » (APK installé, données vides) le restaure en quelques secondes
if ! "$EMULATOR" -list-avds | grep -qx "$AVD"; then
  # avdmanager écrit un « integer expression expected » sans conséquence : son bavardage va dans avd.log
  echo no | "$AVDMANAGER" -s create avd -n "$AVD" -k "$IMAGE_SYSTEME" -d medium_phone > "$VERIF/avd.log" 2>&1 || echec "création de l'AVD impossible : cat $VERIF/avd.log"
  dire "AVD $AVD créé"
fi
EMU_LOG="$VERIF/emulator${VERIF_INSTANCE:+-$VERIF_INSTANCE}.log"
EMPREINTE=$(empreinte)
demarrer() {
  console=$(port_libre 5580 2)
  noter SERIAL "emulator-$console"
  # shellcheck disable=SC2086
  nohup "$EMULATOR" -avd "$AVD" -port "$console" -no-window -no-audio -no-boot-anim $1 > "$EMU_LOG" 2>&1 &
  noter EMU_PID $!
}
demarre() { [ "$("$ADB" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; }
if [ -z "$SERIAL" ] || [ "$(avd_de "$SERIAL")" != "$AVD" ]; then
  [ "$(head -1 "$INSTANTANE" 2>/dev/null)" = "$EMPREINTE" ] || rm -f "$INSTANTANE"
  if [ -f "$INSTANTANE" ]; then
    demarrer "-snapshot propre -no-snapshot-save"
    i=0; until demarre; do i=$((i + 1)); [ $i -lt 60 ] || break; sleep 1; done
    if demarre && grep -q "Successfully loaded snapshot 'propre'" "$EMU_LOG"; then
      dire "émulateur $SERIAL restauré depuis l'instantané propre ($i s)"
      [ "$(sed -n 2p "$INSTANTANE")" = "$(cksum < "$APK" 2>/dev/null)" ] && noter APK_INSTALLE "$SERIAL"
    else
      dire "instantané propre inutilisable ($EMU_LOG) : démarrage à froid"
      "$ADB" -s "$SERIAL" emu kill > /dev/null 2>&1 || true
      kill "$EMU_PID" 2>/dev/null || true
      i=0; while "$ADB" devices | grep -q "^$SERIAL"; do i=$((i + 1)); [ $i -lt 30 ] || break; sleep 1; done
      rm -f "$INSTANTANE"
    fi
  fi
  if [ ! -f "$INSTANTANE" ]; then
    demarrer "-no-snapshot -wipe-data"
    noter APK_INSTALLE ""
    dire "émulateur $SERIAL en démarrage à froid (≈ 1 min, en même temps que le build de l'APK)"
  fi
fi

# 4. APK debug pointé sur l'API, dans le conteneur Flutter amd64 monté sur ce worktree (Gradle reste chaud)
neuf=$(find "$RACINE/app/lib" "$RACINE/app/pubspec.yaml" "$RACINE/app/android/app/src" "$RACINE/app/assets" -newer "$APK" -type f 2>/dev/null | head -1)
# hors de etat.env : l'APK reste bon après cleanup.sh tant que les sources et le port de l'API ne changent pas
if [ ! -f "$APK" ] || [ -n "$neuf" ] || [ "$(cat "$VERIF/apk.port" 2>/dev/null)" != "$PORT" ] || [ "$(cat "$VERIF/apk.langue" 2>/dev/null)" != "$LANGUE_APP" ]; then
  FLUTTER=""
  for c in $(docker ps -q --filter ancestor="$IMAGE_FLUTTER"); do
    docker inspect "$c" --format '{{range .Mounts}}{{.Source}}={{.Destination}} {{end}}' | grep -q "$RACINE=/work " && FLUTTER=$(docker inspect -f '{{.Name}}' "$c" | tr -d /) && break
  done
  if [ -z "$FLUTTER" ]; then
    FLUTTER="flutter-apk-$SLUG"
    docker rm -f "$FLUTTER" > /dev/null 2>&1 || true
    docker run -d --name "$FLUTTER" --label verif-bc="$SLUG" --platform linux/amd64 -v "$RACINE:/work" -w /work/app \
      -v flutter-gradle-amd64:/root/.gradle -v flutter-android-amd64:/root/.android -v flutter-pub-amd64:/root/.pub-cache "$IMAGE_FLUTTER" sleep infinity > /dev/null
    dire "conteneur Flutter $FLUTTER créé (premier build ≈ 2 min)"
  fi
  dire "build de l'APK debug (API=http://10.0.2.2:$PORT)"
  # Dart vise pub.dev en IPv6, injoignable depuis colima : le cache pub partagé suffit d'habitude
  docker exec "$FLUTTER" sh -c 'flutter pub get --offline || flutter pub get' > "$VERIF/apk.log" 2>&1 || echec "flutter pub get en échec : tail $VERIF/apk.log"
  build() { docker exec "$FLUTTER" flutter build apk --no-pub --debug --target-platform android-arm64 "--dart-define=API=http://10.0.2.2:$PORT" "--dart-define=LOCALE=$LANGUE_APP" >> "$VERIF/apk.log" 2>&1; }
  # le premier build dans Docker échoue souvent (surveillance de fichiers) : une seconde tentative
  build || build || echec "build APK en échec : tail -50 $VERIF/apk.log"
  echo "$PORT" > "$VERIF/apk.port"
  echo "$LANGUE_APP" > "$VERIF/apk.langue"
  noter APK_INSTALLE ""
fi

i=0
until demarre; do i=$((i + 1)); [ $i -lt 300 ] || echec "l'émulateur ne démarre pas : tail $EMU_LOG"; sleep 1; done
emulateur_verif
if [ "$APK_INSTALLE" != "$SERIAL" ]; then
  "$ADB" -s "$SERIAL" install -r "$APK" > "$VERIF/install.log" 2>&1 ||
    { "$ADB" -s "$SERIAL" uninstall "$PAQUET" > /dev/null 2>&1; "$ADB" -s "$SERIAL" install "$APK" >> "$VERIF/install.log" 2>&1; } ||
    echec "installation impossible : cat $VERIF/install.log"
  # le nouvel état propre (APK à jour, données vides) : drive.sh y revient avant chaque parcours depuis le début
  "$ADB" -s "$SERIAL" shell pm clear "$PAQUET" > /dev/null
  "$ADB" -s "$SERIAL" emu avd snapshot save propre | grep -q OK || echec "instantané impossible : $ADB -s $SERIAL emu avd snapshot save propre"
  printf '%s\n%s\n' "$EMPREINTE" "$(cksum < "$APK")" > "$INSTANTANE"
  noter APK_INSTALLE "$SERIAL"
  dire "instantané propre enregistré pour $AVD"
fi

dire "prêt : SERIAL=$SERIAL PORT=$PORT (état : .verif/etat.env)"

#!/bin/sh
# Rejoue les flows Maestro sur l'AVD jetable, dans l'ordre, et s'arrête au premier échec (chaque flow part de l'écran où le précédent finit).
# scripts/verif/drive.sh                     parcours complet depuis l'instantané propre : creer-foyer ma-semaine contraintes assistant sejour renommer-foyer changer-foyer courses cuisine supprimer-foyer
# scripts/verif/drive.sh courses cuisine     des flows choisis (sans .yaml), sur l'écran où en est l'app
# scripts/verif/drive.sh --semaine-prete     foyer et semaine validée semés par l'API, puis rejoindre depense assistant sejour renommer-foyer changer-foyer courses cuisine supprimer-foyer
# scripts/verif/drive.sh --depuis-diff       les flows que touche git diff origin/main (courses, cuisine) après --semaine-prete, sinon le parcours complet
# scripts/verif/drive.sh --shards 2          réparti sur deux émulateurs (prend les deux places) : voir la répartition plus bas
. "$(dirname "$0")/commun.sh"
SEMEE=0; SHARDS=1; DIFF=0; FLOWS=""
while [ $# -gt 0 ]; do
  case $1 in
    --semaine-prete) SEMEE=1 ;;
    --depuis-diff) DIFF=1 ;;
    --shards) SHARDS=$2; shift ;;
    -*) echec "option inconnue : $1" ;;
    *) FLOWS="$FLOWS ${1%.yaml}" ;;
  esac
  shift
done
emulateur_verif
api_vivante || echec "l'API ne répond pas : lance scripts/verif/launch.sh"
case $SHARDS in 1 | 2) ;; *) echec "--shards 1 ou 2 (deux places d'émulateur au plus)" ;; esac
[ $SHARDS -eq 2 ] && { [ -z "$FLOWS" ] && [ $DIFF -eq 0 ] || echec "--shards 2 répartit le parcours complet ou --semaine-prete"; }

if [ $DIFF -eq 1 ]; then
  [ -z "$FLOWS" ] || echec "--depuis-diff choisit les flows lui-même"
  # ponytail: seuls courses et cuisine se jouent seuls (après --semaine-prete) ; tout autre fichier de l'app ou du serveur vaut le parcours complet
  choisis=""; complet=0
  for f in $({ git -C "$RACINE" diff origin/main --name-only; git -C "$RACINE" ls-files --others --exclude-standard; } | sort -u); do
    case $f in
      app/lib/courses/* | app/maestro/courses.yaml) choisis="$choisis courses" ;;
      app/lib/cuisine/* | app/maestro/cuisine.yaml) choisis="$choisis cuisine" ;;
      *.md | .claude/* | .github/* | app/test/*) ;;
      *) complet=1 ;;
    esac
  done
  if [ $complet -eq 0 ] && [ -n "$choisis" ]; then
    SEMEE=1
    for f in courses cuisine; do case $choisis in *$f*) FLOWS="$FLOWS $f" ;; esac; done
    FLOWS="rejoindre depense$FLOWS"
    dire "d'après git diff origin/main : --semaine-prete puis $FLOWS"
  else
    dire "d'après git diff origin/main : parcours complet"
  fi
fi

# un parcours depuis le début part de l'instantané propre : app installée, données vides, quel que soit le passage précédent
DEBUT=0
[ -n "$FLOWS" ] && [ $DIFF -eq 0 ] || DEBUT=1
[ $DEBUT -eq 1 ] && restaurer
semer() {
  CODE=$(cd "$RACINE" && node scripts/verif/semaine-prete.ts | sed -n 's/^CODE=//p')
  [ -n "$CODE" ] || echec "scripts/verif/semaine-prete.ts n'a pas rendu de code d'invitation"
  echo "-e CODE=$CODE"
}
ENVS=""
if [ $SEMEE -eq 1 ]; then
  ENVS=$(semer) || exit 1
  [ -n "$FLOWS" ] || FLOWS="rejoindre depense assistant sejour renommer-foyer changer-foyer courses cuisine supprimer-foyer"
fi
[ -n "$FLOWS" ] || FLOWS="creer-foyer ma-semaine contraintes assistant sejour renommer-foyer changer-foyer courses cuisine supprimer-foyer"

RUN="$VERIF/preuves/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN"
echo "$RUN" > "$VERIF/dernier"
: > "$RUN/resultats.txt"
wc -l < "$VERIF/api.log" | tr -d ' ' > "$RUN/api.debut"

# jouer <série> <suffixe des preuves> <env Maestro> <flows> : s'arrête au premier échec
jouer() {
  "$ADB" -s "$1" logcat -c 2>/dev/null || true
  # l'aide d'agent-device (exploration) garde UiAutomation après sa session : le pilote Maestro ne démarrerait pas
  "$ADB" -s "$1" shell am force-stop com.callstack.agentdevice.snapshothelper 2>/dev/null || true
  for f in $4; do
    [ -f "$RACINE/app/maestro/$f.yaml" ] || { echo "$f$2 KO introuvable" >> "$RUN/resultats.txt"; return 1; }
    n="$f$2"
    debut=$(date +%s)
    dire "flow $n"
    # shellcheck disable=SC2086
    if "$MAESTRO" --device "$1" test $3 --format junit --output "$RUN/$n.xml" --debug-output "$RUN/$n" --flatten-debug-output "$RACINE/app/maestro/$f.yaml" > "$RUN/$n.log" 2>&1; then
      echo "$n OK $(($(date +%s) - debut)) s" >> "$RUN/resultats.txt"
    else
      echo "$n KO $(($(date +%s) - debut)) s" >> "$RUN/resultats.txt"
      return 1
    fi
  done
}

statut=0
if [ $SHARDS -eq 1 ]; then
  jouer "$SERIAL" "" "$ENVS" "$FLOWS" || statut=1
else
  # le second émulateur : même base, même API, même APK, son AVD $AVD-2 et son instantané
  VERIF_INSTANCE=2 sh "$RACINE/scripts/verif/launch.sh" > "$VERIF/launch-2.log" 2>&1 || echec "second émulateur : tail $VERIF/launch-2.log"
  SERIAL2=$(sed -n 's/^SERIAL=//p' "$VERIF/etat-2.env")
  [ "$(avd_de "$SERIAL2")" = "$AVD-2" ] || echec "$SERIAL2 n'est pas l'AVD jetable $AVD-2"
  restaurer "$SERIAL2"
  # flows chaînés : chaque émulateur joue une chaîne entière ; seul ce qui suit --semaine-prete se coupe, un foyer semé par chaîne
  ENVS2=$(semer) || exit 1
  if [ $SEMEE -eq 1 ]; then
    FLOWS="rejoindre depense assistant sejour renommer-foyer changer-foyer courses"; FLOWS2="rejoindre cuisine supprimer-foyer"
  else
    FLOWS="creer-foyer ma-semaine contraintes"; FLOWS2="rejoindre depense assistant sejour renommer-foyer changer-foyer courses cuisine supprimer-foyer"
  fi
  dire "émulateur 1 ($SERIAL) : $FLOWS · émulateur 2 ($SERIAL2) : $FLOWS2"
  jouer "$SERIAL2" "@2" "$ENVS2" "$FLOWS2" &
  shard2=$!
  jouer "$SERIAL" "" "$ENVS" "$FLOWS" || statut=1
  wait $shard2 || statut=1
fi
cat "$RUN/resultats.txt"
dire "preuves : scripts/verif/evidence.sh (dossier $RUN)"
exit $statut

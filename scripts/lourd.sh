#!/bin/sh
# Un seul travail lourd à la fois sur homeServer1 : `lourd.sh <durée max> <commande…>`, le même code dans Cocotte et MovieGate.
# Ensemble, deux travaux lourds dépassent les 6 Go de la tranche des runners. Le noyau sert le verrou « lourd » par ordre d'arrivée ;
# les contrôles de PR passent d'abord « porte », un par un : une mise en ligne (LOURD_DEVANT=true) n'attend que le travail en cours
# et une PR au plus, et cette PR garde son tour même si d'autres mises en ligne arrivent derrière elle.
# Les verrous tombent avec le processus, même tué. La durée max commence une fois le verrou pris.
set -eu
dossier=${LOURD_VERROUS:-/tmp}
lourd=$dossier/homeserver1-lourd.lock porte=$dossier/homeserver1-porte.lock
touch "$lourd" "$porte"
max=$1
shift
set -- flock "$lourd" timeout --kill-after=30 "$max" "$@"
[ "${LOURD_DEVANT:-}" = true ] || set -- flock "$porte" "$@"
exec "$@"

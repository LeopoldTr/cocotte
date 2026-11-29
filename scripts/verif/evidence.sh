#!/bin/sh
# Rassemble les preuves du dernier drive.sh dans son dossier et écrit resume.txt.
. "$(dirname "$0")/commun.sh"
[ -f "$VERIF/dernier" ] || echec "aucun run : lance scripts/verif/drive.sh"
RUN=$(cat "$VERIF/dernier")
tail -n +"$(($(cat "$RUN/api.debut" 2>/dev/null || echo 0) + 1))" "$VERIF/api.log" > "$RUN/api.log" 2>/dev/null
: > "$RUN/logcat.txt"
# drive.sh --shards 2 : le journal du second émulateur suit celui du premier
for s in "$SERIAL" $(sed -n 's/^SERIAL=//p' "$VERIF/etat-2.env" 2>/dev/null); do
  "$ADB" -s "$s" logcat -d 2>/dev/null | grep -E " (flutter|AndroidRuntime|DEBUG)\b|FATAL" | tail -300 | sed "s/^/$s /" >> "$RUN/logcat.txt"
done
(cd "$RACINE" && node scripts/verif/etat.ts > "$RUN/etat.txt" 2>&1)
{
  echo "run : $RUN"
  echo "worktree : $RACINE @ $(git -C "$RACINE" rev-parse --short HEAD)$(git -C "$RACINE" diff --quiet HEAD || echo ' (modifs non commitées)')"
  echo "émulateur : $SERIAL ($AVD) · API sur $PORT"
  echo
  cat "$RUN/resultats.txt"
  for f in $(awk '$2 == "KO" {print $1}' "$RUN/resultats.txt"); do
    echo
    echo "échec de $f :"
    grep -o 'message="[^"]*"' "$RUN/$f.xml" 2>/dev/null | head -3 | sed 's/^message=/  /'
    grep -E "FAILED|Element not found|Assertion" "$RUN/$f.log" | head -5 | sed 's/^/  /'
    find "$RUN/$f" -name '*.png' 2>/dev/null | sed 's/^/  capture : /'
  done
  echo
  echo "erreurs de l'API : $(grep -ciE 'error|erreur' "$RUN/api.log" 2>/dev/null) lignes (api.log)"
  echo "plantages Android : $(grep -c 'FATAL' "$RUN/logcat.txt" 2>/dev/null) (logcat.txt)"
  echo "état de la base : etat.txt"
} > "$RUN/resume.txt"
cat "$RUN/resume.txt"

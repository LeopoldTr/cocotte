# Ce qu'un flow peut viser sur l'écran courant, en une ligne par élément : python3 app/maestro/ecran.py emulator-5554
import json
import subprocess
import sys

sortie = subprocess.run([f"{subprocess.os.path.expanduser('~')}/.maestro/bin/maestro", "--device", sys.argv[1], "hierarchy"], capture_output=True, text=True).stdout


def parcourir(n):
    a = n.get("attributes", {})
    texte = a.get("text") or a.get("accessibilityText") or a.get("hintText") or ""
    if texte or a.get("resource-id"):
        print(f"[{a['resource-id']}]" if a.get("resource-id") else "", texte.replace("\n", " | ")[:100], "*" if a.get("clickable") == "true" else "")
    for c in n.get("children", []):
        parcourir(c)


parcourir(json.loads(sortie[sortie.index("{"):]))

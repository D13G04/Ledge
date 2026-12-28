#!/bin/zsh
# ./essayer.sh [--vue-ensemble]   (l'option ouvre brièvement Mission Control)
# Joue les essais de l'app réelle sans toucher au Dock, aux réglages ni aux autres apps.
P="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}/Build/Products/Debug"
d=$(mktemp -d); r="$d/resultat.json"
hdiutil create -quiet -size 4m -fs HFS+ -volname LedgeEssai "$d/essai.dmg" && hdiutil attach -quiet "$d/essai.dmg"
(sleep 115; pkill -f "$P/Ledge.app/Contents/MacOS/Ledge") &   # garde-fou si l’app se bloque
garde=$!
open -W -n "$P/Ledge.app" --args --garder-dock --donnees "$d" --cibles local.ledge.AppFactice --essais "$r" "$@"
kill $garde 2>/dev/null
python3 -I -c 'import json,sys
for x in json.load(open(sys.argv[1])): print("OK " if x["reussi"] else "KO ", x["nom"], "|", x["detail"])' "$r"

[[ -d /Volumes/LedgeEssai ]] && hdiutil detach -quiet /Volumes/LedgeEssai
rm -f "$d/essai.dmg"
"${0:A:h}/oublier-copies.sh"

#!/bin/zsh
# Joue les essais de l'app réelle sans toucher au Dock, aux réglages ni aux autres apps.
P="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}/Build/Products/Debug"
d=$(mktemp -d); r="$d/resultat.json"
open -W -n "$P/Ledge.app" --args --garder-dock --donnees "$d" --cibles local.ledge.AppFactice --essais "$r"
python3 -I -c 'import json,sys
for x in json.load(open(sys.argv[1])): print("OK " if x["reussi"] else "KO ", x["nom"], "|", x["detail"])' "$r"

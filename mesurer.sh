#!/bin/zsh
# Mesure la consommation au repos pendant 45 s, sans toucher au Dock ni aux réglages.
# À lancer Ledge fermé, écran déverrouillé, sans toucher à la barre.
P="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}/Build/Products/Release/Ledge.app"
[[ -d "$P" ]] || P="${0:A:h}/Livraison/Ledge.app"
d=$(mktemp -d); open -W -n "$P" --args --garder-dock --donnees "$d" --mesure "$d/mesure.txt"; cat "$d/mesure.txt"
"${0:A:h}/oublier-copies.sh"

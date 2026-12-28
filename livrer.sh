#!/bin/zsh
# ./livrer.sh  Compile en Release et remplace /Applications/Ledge.app (accord du 29 décembre 2026).
# Hors de Documents, iCloud ne modifie plus l'app et sa signature reste valable.
# La version précédente reste dans le dossier temporaire, une seule, sans « .app » pour ne pas apparaître dans Spotlight.
cd "${0:A:h}"
cible="${LEDGE_CIBLE:-/Applications}/Ledge.app"
p="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}"
LEDGE_PRODUITS="$p" ./construire.sh Release || exit 1
if [[ -d "$cible" && "$(defaults read "$cible/Contents/Info" CFBundleIdentifier 2>/dev/null)" != local.ledge.Ledge ]]; then
  echo "ERREUR : $cible n'est pas notre app, rien n'est remplacé."; exit 1
fi
nouvelle="${cible:h}/.Ledge-nouvelle"
rm -rf "$nouvelle"
ditto "$p/Build/Products/Release/Ledge.app" "$nouvelle" && codesign --verify --strict "$nouvelle" || exit 1
avant="${TMPDIR:-/tmp}/ledge-precedente"
rm -rf "$avant"
[[ -d "$cible" ]] && mv "$cible" "$avant"
mv "$nouvelle" "$cible" && codesign --verify --strict -v "$cible" || exit 1
rm -rf "$p/Build/Products/Release/Ledge.app"
./oublier-copies.sh
# Une app marquée « quarantaine » est bloquée par macOS (vu le 29 décembre 2026).
sleep 3
if xattr -p com.apple.quarantine "$cible" >/dev/null 2>&1; then echo "ERREUR : $cible est en quarantaine, macOS refusera de l'ouvrir."; exit 1; fi

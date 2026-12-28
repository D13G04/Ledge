#!/bin/zsh
# ./livrer.sh  Compile en Release et remplace Livraison/Ledge.app.
# La version précédente reste dans le dossier temporaire, une seule, sans « .app » pour ne pas apparaître dans Spotlight.
cd "${0:A:h}"
p="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}"
LEDGE_PRODUITS="$p" ./construire.sh Release || exit 1
mkdir -p Livraison
ditto "$p/Build/Products/Release/Ledge.app" Livraison/Ledge-nouvelle.app && codesign --verify Livraison/Ledge-nouvelle.app || exit 1
avant="${TMPDIR:-/tmp}/ledge-precedente"
rm -rf "$avant"
[[ -d Livraison/Ledge.app ]] && mv Livraison/Ledge.app "$avant"
mv Livraison/Ledge-nouvelle.app Livraison/Ledge.app && codesign --verify -v Livraison/Ledge.app
rm -rf "$p/Build/Products/Release/Ledge.app"
./oublier-copies.sh
# Une app marquée « quarantaine » est bloquée par macOS (vu le 29 décembre 2026). On vérifie après le passage d'iCloud.
sleep 8
if xattr -p com.apple.quarantine Livraison/Ledge.app >/dev/null 2>&1; then echo "ERREUR : Livraison/Ledge.app est en quarantaine, macOS refusera de l'ouvrir."; exit 1; fi

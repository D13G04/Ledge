#!/bin/zsh
# ./construire.sh [Debug|Release|test]
# « netrc » : sans cela, le téléchargement de Sparkle demande un accès au trousseau et attend une réponse à l'écran.
# Les produits vont dans un dossier temporaire : iCloud ajoute à ceux de Documents des attributs que codesign refuse.
cd "${0:A:h}"
reglages=(-project Ledge.xcodeproj -scheme Ledge -derivedDataPath "${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}" -destination "platform=macOS,arch=arm64" -packageAuthorizationProvider netrc)
if [[ "${1:-}" == test ]]; then xcodebuild "${reglages[@]}" -quiet test
else xcodebuild "${reglages[@]}" -configuration "${1:-Debug}" -quiet build; fi
sortie=$?
./oublier-copies.sh
exit $sortie

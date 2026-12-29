#!/bin/zsh
# ./livrer.sh  Prépare la version de publication et remplace /Applications/Ledge.app (accord du 29 décembre 2026).
# Même certificat que la version publique : les autorisations et les mises à jour Sparkle continuent de marcher.
# Hors de Documents, iCloud ne modifie plus l'app et sa signature reste valable.
# La version précédente reste dans le dossier temporaire, une seule, sans « .app » pour ne pas apparaître dans Spotlight.
cd "${0:A:h}"
cible="${LEDGE_CIBLE:-/Applications}/Ledge.app"
ident=$(defaults read "$cible/Contents/Info" CFBundleIdentifier 2>/dev/null)
if [[ -d "$cible" && "$ident" != io.github.d13g04.Ledge && "$ident" != local.ledge.Ledge ]]; then
  echo "ERREUR : $cible n'est pas notre app, rien n'est remplacé."; exit 1
fi
t=$(mktemp -d); trap 'hdiutil detach -quiet "$t/disque" 2>/dev/null; rm -rf "$t/sortie"; rmdir "$t/disque" "$t" 2>/dev/null' EXIT
mkdir "$t/disque"
LEDGE_ESSAI=1 LEDGE_SORTIE="$t/sortie" ./preparer-version.sh || exit 1
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$t/disque" "$t"/sortie/Ledge-*.dmg || exit 1
nouvelle="${cible:h}/.Ledge-nouvelle"
rm -rf "$nouvelle"
ditto "$t/disque/Ledge.app" "$nouvelle" && codesign --verify --strict "$nouvelle" || exit 1
avant="${TMPDIR:-/tmp}/ledge-precedente"
rm -rf "$avant"
[[ -d "$cible" ]] && mv "$cible" "$avant"
mv "$nouvelle" "$cible" && codesign --verify --strict -v "$cible" || exit 1
./oublier-copies.sh
# Une app marquée « quarantaine » est bloquée par macOS (vu le 29 décembre 2026).
sleep 3
if xattr -p com.apple.quarantine "$cible" >/dev/null 2>&1; then echo "ERREUR : $cible est en quarantaine, macOS refusera de l'ouvrir."; exit 1; fi

#!/bin/zsh
# ./sauvegarder-cles.sh <dossier>
# Copie les clés de publication (certificat « Ledge » et clé Sparkle) dans une image disque chiffrée.
# macOS demande un mot de passe à choisir : sans lui, la copie est inutilisable. À garder hors de ce Mac.
set -u
nom="Ledge publication (trousseau)"
trousseau="$HOME/Library/Keychains/ledge-publication.keychain-db"
dossier="${1:?usage : ./sauvegarder-cles.sh <dossier>}"
[[ -d "$dossier" ]] || { echo "Dossier introuvable : $dossier"; exit 1; }
[[ "$(git -C "$dossier" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]] && { echo "Refusé : ce dossier est dans un dépôt git."; exit 1; }
copie="${dossier:A}/Ledge-cles-$(date +%Y-%m-%d).dmg"
[[ -e "$copie" ]] && { echo "Existe déjà : $copie"; exit 1; }
umask 077
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir "$t/cles"
cp "$trousseau" "$t/cles/" && security find-generic-password -s "$nom" -w > "$t/cles/mot-de-passe-du-trousseau.txt" || exit 1
cat > "$t/cles/LISEZMOI.txt" <<P
Clés de publication de Ledge.
Pour les remettre sur un Mac :
1. Copier ledge-publication.keychain-db dans ~/Library/Keychains/
2. Dans le Terminal, sur une seule ligne, puis coller le contenu de mot-de-passe-du-trousseau.txt :
   security add-generic-password -a ledge -s "$nom" -T /usr/bin/security -w
P
hdiutil create -quiet -encryption AES-256 ${LEDGE_ESSAI:+-stdinpass} -volname "Ledge clés" -srcfolder "$t/cles" -format UDZO "$copie" || { echo "ERREUR : copie non créée."; exit 1; }
echo "Copie chiffrée : $copie"

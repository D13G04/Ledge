#!/bin/zsh
# ./sauvegarder-cles.sh <dossier>
# Copie les clés de publication (certificat « Ledge » et clé Sparkle) dans une image disque chiffrée.
# Le script demande un mot de passe à choisir : sans lui, la copie est inutilisable. À garder hors de ce Mac.
set -u
nom="Ledge publication (trousseau)"
trousseau="$HOME/Library/Keychains/ledge-publication.keychain-db"
dossier="${1:?usage : ./sauvegarder-cles.sh <dossier>}"
[[ -d "$dossier" ]] || { echo "Dossier introuvable : $dossier"; exit 1; }
[[ "$(git -C "$dossier" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]] && { echo "Refusé : ce dossier est dans un dépôt git."; exit 1; }
copie="${dossier:A}/Ledge-cles-$(date +%Y-%m-%d).dmg"
[[ -e "$copie" ]] && { echo "Existe déjà : $copie"; exit 1; }
print "Choisis un mot de passe pour cette copie, 12 caractères au moins. Rien ne s'affiche pendant que tu tapes."
read -rs "mdp?Mot de passe : " || exit 1; print
read -rs "mdp2?Encore une fois : " || exit 1; print
[[ "$mdp" == "$mdp2" ]] || { echo "Les deux mots de passe sont différents. Relance la commande."; exit 1; }
(( ${#mdp} >= 12 )) || { echo "Mot de passe trop court. Relance la commande."; exit 1; }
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
detail=$(print -rn -- "$mdp" | hdiutil create -encryption AES-256 -stdinpass -volname "Ledge clés" -srcfolder "$t/cles" -format UDZO "$copie" 2>&1) \
  || { echo "ERREUR : copie non créée. $detail"; exit 1; }
print -rn -- "$mdp" | hdiutil verify -quiet -stdinpass "$copie" || { echo "ERREUR : la copie ne se relit pas."; exit 1; }
echo "Copie chiffrée : $copie"

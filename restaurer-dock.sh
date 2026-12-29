#!/bin/zsh
# Remet le Dock d'Apple dans l'état sauvegardé par Ledge. Fonctionne sans Ledge.
#   ./restaurer-dock.sh             annule le masquage en cours
#   ./restaurer-dock.sh --premiere  revient à la toute première sauvegarde
# LEDGE_DOSSIER et LEDGE_DOMAINE servent uniquement aux essais.
set -u
# Messages en français ou en anglais, selon la première langue du Mac.
langue=$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)
dire() { [[ "$langue" == *fr* ]] && echo "$1" || echo "$2"; }
dossier="${LEDGE_DOSSIER:-$HOME/Library/Application Support/Ledge}"
domaine="${LEDGE_DOMAINE:-com.apple.dock}"
sauvegarde="$dossier/dock-origine.plist"
if [[ "${1:-}" == "--premiere" ]]; then
  sauvegarde="$dossier/dock-premiere-sauvegarde.plist"
  [[ -f "$dossier/dock-premiere-sauvegarde-2.plist" ]] && sauvegarde="$dossier/dock-premiere-sauvegarde-2.plist"
fi

if pgrep -x Ledge >/dev/null && [[ "$domaine" == "com.apple.dock" ]]; then
  dire "Ledge est ouvert : quitte-le d'abord, il remettra le Dock lui-même." "Ledge is open: quit it first, it will restore the Dock itself."; exit 1
fi
if [[ ! -f "$sauvegarde" ]]; then
  dire "Aucune sauvegarde ici : le Dock n'est pas masqué par Ledge." "No backup here: the Dock isn't hidden by Ledge."; exit 0
fi
plutil -lint -s "$sauvegarde" || { dire "Sauvegarde illisible : $sauvegarde" "Unreadable backup: $sauvegarde"; exit 1 }

cles=(autohide autohide-delay autohide-time-modifier)
# Les sauvegardes récentes couvrent aussi la taille du Dock.
plutil -type ledge-cles "$sauvegarde" >/dev/null 2>&1 && cles+=(tilesize)
for cle in $cles; do
  if type=$(plutil -type "$cle" "$sauvegarde" 2>/dev/null); then
    valeur=$(plutil -extract "$cle" raw -o - "$sauvegarde")
    case "$type" in
      bool) defaults write "$domaine" "$cle" -bool "$valeur" ;;
      integer) defaults write "$domaine" "$cle" -int "$valeur" ;;
      float) defaults write "$domaine" "$cle" -float "$valeur" ;;
      *) dire "Type inattendu pour $cle : $type" "Unexpected type for $cle: $type"; exit 1 ;;
    esac
    echo "$cle = $valeur"
  else
    defaults delete "$domaine" "$cle" 2>/dev/null
    dire "$cle : absent, comme à l'origine" "$cle: not set, as it was originally"
  fi
done
[[ "$domaine" == "com.apple.dock" ]] && killall Dock
[[ "$sauvegarde" == *dock-origine.plist ]] && rm "$sauvegarde"
dire "Le Dock d'Apple est remis." "Apple's Dock is back."

#!/bin/zsh
# Retire du registre des apps de macOS les copies de travail de Ledge, pour que Spotlight ne montre que /Applications/Ledge.app.
# N'efface aucun fichier et ne touche à aucune autre app.
ls=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$ls" -dump 2>/dev/null | sed -nE 's/^path: +(.*\/(Ledge|AppFactice|Ledge-ancienne)\.app) \(0x[0-9a-f]+\)$/\1/p' | sort -u |
while IFS= read -r copie; do
  case "$copie" in
    */Build/Products/*|*/T/tmp.*/Ledge-ancienne.app) "$ls" -u "$copie" >/dev/null 2>&1 ;;
  esac
done
true

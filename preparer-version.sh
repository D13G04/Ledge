#!/bin/zsh
# ./preparer-version.sh   Prépare une version à publier, SANS rien publier.
# Compile, signe avec le certificat « Ledge », contrôle, puis écrit dans Publication/<version>/ :
#   Ledge-<version>.dmg   le fichier à télécharger, aussi utilisé par Sparkle
#   appcast.xml           l'annonce lue par les Ledge déjà installées
# Avant : augmenter MARKETING_VERSION et CURRENT_PROJECT_VERSION, et écrire nouveautes/<version>.html.
# Essais seulement : LEDGE_ESSAI=1 (accepte des changements non enregistrés), LEDGE_SORTIE, LEDGE_ADRESSE,
#                    LEDGE_VERSION et LEDGE_NUMERO.
set -eu
setopt pipe_fail
cd "${0:A:h}"
empreinte=17DF070F1233B664D407AE1471F588331AE0C07D
cle_publique="cDajBOfexjVQBJ5BBIhlTHDgpT6YlLkP7ByqOe4JtsQ="
identifiant=io.github.d13g04.Ledge
trousseau="$HOME/Library/Keychains/ledge-publication.keychain-db"
produits="${TMPDIR:-/tmp}/ledge-publication"
refus() { print -u2 "ERREUR : $1"; exit 1; }

if [[ -z "${LEDGE_ESSAI:-}" && -n "$(git status --porcelain)" ]]; then refus "des changements ne sont pas enregistrés dans git."; fi

# 1. Compiler, sans la signature de développement. Les chemins de ce Mac sont remplacés dans l'app.
reglages=(CODE_SIGNING_ALLOWED=NO DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=non-global
  "OTHER_SWIFT_FLAGS=-file-prefix-map ${PWD}=. -file-prefix-map ${HOME}=~ -no-toolchain-stdlib-rpath")
[[ -n "${LEDGE_VERSION:-}" ]] && reglages+=("MARKETING_VERSION=$LEDGE_VERSION")
[[ -n "${LEDGE_NUMERO:-}" ]] && reglages+=("CURRENT_PROJECT_VERSION=$LEDGE_NUMERO")
[[ -n "${LEDGE_ADRESSE:-}" ]] && reglages+=("LEDGE_APPCAST=$LEDGE_ADRESSE/appcast.xml")
xcodebuild -project Ledge.xcodeproj -scheme Ledge -configuration Release -derivedDataPath "$produits" \
  -destination "platform=macOS,arch=arm64" -packageAuthorizationProvider netrc -quiet build "${reglages[@]}"
t=$(mktemp -d)
trap 'rm -rf "$t"; security lock-keychain "$trousseau" 2>/dev/null; ./oublier-copies.sh' EXIT
mkdir "$t/disque"
app="$t/disque/Ledge.app"
ditto "$produits/Build/Products/Release/Ledge.app" "$app"
rm -rf "$produits/Build/Products/Release/Ledge.app"
cp restaurer-dock.sh "$app/Contents/Resources/"
install -m 644 "$produits/SourcePackages/checkouts/Sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }
# Essais : macOS refuse sinon une adresse « http » sur ce Mac.
[[ -n "${LEDGE_ADRESSE:-}" ]] && /usr/libexec/PlistBuddy -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" "$app/Contents/Info.plist"
version=$(info CFBundleShortVersionString); numero=$(info CFBundleVersion)
notes="nouveautes/$version.html"; [[ -f "$notes" ]] || refus "$notes manque."
adresse="${LEDGE_ADRESSE:-https://github.com/D13G04/Ledge/releases/download/v$version}"

# 2. Signer, de l'intérieur vers l'extérieur.
security unlock-keychain -p "$(security find-generic-password -s 'Ledge publication (trousseau)' -w)" "$trousseau"
signer() { codesign --force --sign "$empreinte" --keychain "$trousseau" --timestamp=none "$1" 2>&1 | grep -v 'replacing existing signature' || true; }
sparkle="$app/Contents/Frameworks/Sparkle.framework"
for x in "$sparkle"/Versions/B/XPCServices/*.xpc "$sparkle/Versions/B/Updater.app" "$sparkle/Versions/B/Autoupdate" "$sparkle"; do signer "$x"; done
signer "$app"

# 3. Contrôler. Sparkle accepterait un autre certificat : c'est ici qu'il faut l'arrêter,
#    car macOS retirerait alors leurs autorisations aux utilisateurs.
codesign --verify --deep --strict -R "=identifier \"$identifiant\" and certificate leaf = H\"$empreinte\"" "$app" || refus "signature inattendue."
for x in "$app" "$sparkle/Versions/B/Updater.app" "$sparkle/Versions/B/Autoupdate"; do
  detail=$(codesign -dvvv "$x" 2>&1)
  [[ $'\n'"$detail"$'\n' == *$'\nAuthority=Ledge\n'* ]] || refus "certificat inattendu : $x"
  [[ $'\n'"$detail"$'\n' == *$'\nTeamIdentifier=not set\n'* ]] || refus "identifiant d'équipe présent : $x"
done
[[ "$(info CFBundleIdentifier)" == "$identifiant" ]] || refus "identifiant inattendu."
[[ "$(info SUPublicEDKey)" == "$cle_publique" ]] || refus "clé publique Sparkle inattendue."
[[ -n "${LEDGE_ADRESSE:-}" || "$(info SUFeedURL)" == https://github.com/D13G04/Ledge/* ]] || refus "adresse des mises à jour inattendue."
dernier=0
for f in Publication/*/appcast.xml(N); do [[ "$f" == "Publication/$version/appcast.xml" ]] && continue
  n=$(sed -nE 's:.*<sparkle\:version>([0-9]+)<.*:\1:p' "$f"); (( n > dernier )) && dernier=$n; done
(( numero > dernier )) || refus "le numéro interne $numero doit dépasser $dernier."
equipe=$(sed -nE 's/^ *DEVELOPMENT_TEAM *= *([A-Z0-9]+).*/\1/p' Signature.local.xcconfig 2>/dev/null || true)
for m in "${HOME:h}/" "/var/folders/" "$(id -un)" "$(git config user.email)" ${=$(id -F)} $equipe; do
  [[ ${#m} -ge 4 ]] || continue
  if trouve=$(grep -rliaF -- "$m" "$app"); then refus "information privée dans l'app (${m[1,3]}…) : ${trouve//$t\/disque\//}"; fi
done
[[ -z "$(find "$app" \( -name embedded.provisionprofile -o -name '*.dSYM' -o -name CLAUDE.md -o -name RAPPORT.md \))" ]] || refus "fichier interdit dans l'app."
xattr -cr "$app"; codesign --verify --deep --strict "$app"

# 4. Fabriquer le fichier et l'annonce.
sortie="${LEDGE_SORTIE:-Publication/$version}"; mkdir -p "$sortie"
fichier="$sortie/Ledge-$version.dmg"; rm -f "$fichier"
ln -s /Applications "$t/disque/Applications"
cp LICENSE "$t/disque/LICENSE.txt"
hdiutil create -quiet -volname "Ledge $version" -srcfolder "$t/disque" -fs HFS+ -format ULFO "$fichier"
outil="$produits/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
signature=$(security find-generic-password -s 'Ledge Sparkle' -w "$trousseau" | "$outil" --ed-key-file - "$fichier")
[[ "$signature" == *edSignature=* ]] || refus "signature Sparkle manquante."
cat > "$sortie/appcast.xml" <<P
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Ledge</title>
    <item>
      <title>$version</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$numero</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description><![CDATA[$(<"$notes")]]></description>
      <enclosure url="$adresse/Ledge-$version.dmg" type="application/octet-stream" $signature/>
    </item>
  </channel>
</rss>
P
plutil -convert xml1 -o /dev/null "$sortie/appcast.xml" 2>/dev/null || xmllint --noout "$sortie/appcast.xml"
print "Prêt, rien n'est publié : Ledge $version ($numero)"
ls -lh "$sortie"

#!/bin/bash
# Baut Finanzmappe.app aus dem Quellcode.
#
# Umgebungsvariablen (optional):
#   BUILD_NUMMER  fortlaufende Build-Nummer (GitHub setzt sie automatisch)
#   VERSION       sichtbare Versionsnummer, Standard 2.0.<BUILD_NUMMER>
#   ARCHS         z. B. "--arch arm64 --arch x86_64" für eine Universal-App
#   ZIP=1         zusätzlich Finanzmappe.zip für ein Release erzeugen
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="${BUILD_NUMMER:-0}"
VERSION="${VERSION:-2.0.$BUILD}"
ARCHS="${ARCHS:-}"

echo "▸ Baue Finanzmappe $VERSION (Build $BUILD)"
# shellcheck disable=SC2086
swift build -c release $ARCHS
# shellcheck disable=SC2086
BIN="$(swift build -c release $ARCHS --show-bin-path)/Finanzmappe"

APP="Finanzmappe.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Finanzmappe"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

if [ "${ZIP:-0}" = "1" ]; then
    rm -f Finanzmappe.zip
    ditto -c -k --keepParent "$APP" Finanzmappe.zip
    echo "▸ Finanzmappe.zip erstellt"
fi
echo "✓ Fertig: $APP"

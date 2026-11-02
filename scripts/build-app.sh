#!/bin/bash
# Baut Finanzmappe.app aus dem Quellcode.
#
# Umgebungsvariablen (optional):
#   BUILD_NUMMER  fortlaufende Build-Nummer (GitHub setzt sie automatisch)
#   VERSION       sichtbare Versionsnummer (GitHub: aus version.txt + Zählung), Standard <VERSION>.0
#   ARCHS         z. B. "--arch arm64 --arch x86_64" für eine Universal-App
#   ZIP=1         zusätzlich Finanzmappe.zip für ein Release erzeugen
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="${BUILD_NUMMER:-0}"
VERSION="${VERSION:-$(head -1 version.txt | tr -d '[:space:]').0}"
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

# Liquid-Glass-Icon (macOS 26): Resources/AppIcon.icon mit actool ab Xcode 26 übersetzen.
# Ohne passendes Xcode bleibt das klassische AppIcon.icns (läuft auch auf macOS 14/15).
icon_bauen() {
    [ -d Resources/AppIcon.icon ] || return 1
    local beste="" beste_version=0
    for x in /Applications/Xcode*.app; do
        [ -d "$x/Contents/Developer" ] || continue
        local v
        v=$(DEVELOPER_DIR="$x/Contents/Developer" xcrun actool --version 2>/dev/null \
            | grep -A1 short-bundle-version | tail -1 | sed -E 's/[^0-9.]//g' | cut -d. -f1)
        if [ -n "$v" ] && [ "$v" -ge 26 ] && [ "$v" -gt "$beste_version" ]; then
            beste="$x"; beste_version="$v"
        fi
    done
    [ -n "$beste" ] || { echo "::warning title=App-Icon::Kein Xcode 26 gefunden – klassisches Icon"; return 1; }
    local tmp
    tmp=$(mktemp -d)
    DEVELOPER_DIR="$beste/Contents/Developer" xcrun actool Resources/AppIcon.icon \
        --compile "$tmp" \
        --app-icon AppIcon \
        --enable-on-demand-resources NO \
        --development-region de \
        --target-device mac \
        --platform macosx \
        --include-all-app-icons \
        --minimum-deployment-target 14.0 \
        --output-partial-info-plist "$tmp/partial.plist" \
        --standalone-icon-behavior all >/dev/null || return 1
    [ -f "$tmp/Assets.car" ] || return 1
    cp "$tmp/Assets.car" "$APP/Contents/Resources/Assets.car"
    [ -f "$tmp/AppIcon.icns" ] && cp "$tmp/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
    echo "::notice title=App-Icon::Liquid-Glass-Icon mit $(basename "$beste") gebaut ($(ls "$tmp" | tr '\n' ' '))"
}
icon_bauen || echo "▸ Klassisches Icon verwendet"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

if [ "${ZIP:-0}" = "1" ]; then
    rm -f Finanzmappe.zip
    ditto -c -k --keepParent "$APP" Finanzmappe.zip
    echo "▸ Finanzmappe.zip erstellt"
fi
echo "✓ Fertig: $APP"

#!/bin/bash
# Lädt die neueste Finanzmappe von GitHub und installiert sie in den Programme-Ordner.
# Deine Daten bleiben erhalten – sie liegen getrennt von der App.
#
# Einmalig wird nach einem GitHub-Lese-Schlüssel gefragt. Er wird unter
# ~/Library/Application Support/Finanzmappe/github-token gespeichert (nur für dich lesbar)
# und auch von der App für den Update-Knopf benutzt.
set -euo pipefail

REPO="Timo-Swk/finanzmappe"
ORDNER="$HOME/Library/Application Support/Finanzmappe"
TOKEN_DATEI="$ORDNER/github-token"

echo ""
echo "▸ Finanzmappe installieren"
echo ""

mkdir -p "$ORDNER"
if [ ! -s "$TOKEN_DATEI" ]; then
    echo "Einmalig wird ein GitHub-Lese-Schlüssel benötigt (beginnt mit github_pat_)."
    printf "Schlüssel einfügen und Enter drücken: "
    read -rs TOKEN
    echo ""
    printf "%s" "$TOKEN" > "$TOKEN_DATEI"
    chmod 600 "$TOKEN_DATEI"
fi
TOKEN="$(cat "$TOKEN_DATEI")"

ARBEIT="$(mktemp -d)"
trap 'rm -rf "$ARBEIT"' EXIT

echo "▸ Suche neueste Version …"
HTTP=$(curl -sS -o "$ARBEIT/release.json" -w "%{http_code}" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO/releases/latest")
if [ "$HTTP" != "200" ]; then
    echo "✗ GitHub antwortet mit $HTTP."
    if [ "$HTTP" = "401" ] || [ "$HTTP" = "403" ]; then
        echo "  Der Schlüssel wurde abgelehnt. Er wird gelöscht – starte das Skript neu und gib einen gültigen ein."
        rm -f "$TOKEN_DATEI"
    fi
    exit 1
fi

NAME=$(plutil -extract name raw -o - "$ARBEIT/release.json" 2>/dev/null || echo "neueste Version")
ASSET=""
i=0
while ASSET_NAME=$(plutil -extract "assets.$i.name" raw -o - "$ARBEIT/release.json" 2>/dev/null); do
    if [ "${ASSET_NAME##*.}" = "zip" ]; then
        ASSET=$(plutil -extract "assets.$i.id" raw -o - "$ARBEIT/release.json")
        break
    fi
    i=$((i + 1))
done
if [ -z "$ASSET" ]; then
    echo "✗ Im Release wurde keine App gefunden."
    exit 1
fi

echo "▸ Lade $NAME …"
curl -sSL -o "$ARBEIT/Finanzmappe.zip" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Accept: application/octet-stream" \
    "https://api.github.com/repos/$REPO/releases/assets/$ASSET"
ditto -x -k "$ARBEIT/Finanzmappe.zip" "$ARBEIT"

ZIEL="/Applications"
if [ ! -w "$ZIEL" ]; then
    ZIEL="$HOME/Applications"
    mkdir -p "$ZIEL"
fi
osascript -e 'quit app "Finanzmappe"' >/dev/null 2>&1 || true
sleep 1
rm -rf "$ZIEL/Finanzmappe.app"
mv "$ARBEIT/Finanzmappe.app" "$ZIEL/"
xattr -dr com.apple.quarantine "$ZIEL/Finanzmappe.app" 2>/dev/null || true

echo ""
echo "✓ $NAME installiert: $ZIEL/Finanzmappe.app"
echo "  Künftige Updates: einfach in der App auf „Jetzt aktualisieren“ klicken."
echo ""
open "$ZIEL/Finanzmappe.app"

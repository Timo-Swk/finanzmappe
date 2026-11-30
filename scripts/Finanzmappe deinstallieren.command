#!/bin/bash
# Entfernt die Finanzmappe restlos: App, Einstellungen, Autostart, GitHub-Schlüssel, aufgehobene Vorversion,
# Mitteilungen und macOS-Freigaben. Deine Finanzdaten (Finanzmappe.json + Sicherungen) bleiben,
# außer du sagst am Ende ausdrücklich „j“.
# (Dasselbe macht auch Einstellungen → „Finanzmappe restlos deinstallieren …“ in der App.)
set -uo pipefail
BUNDLE_ID="de.privat.finanzmappe"

echo ""
echo "▸ Finanzmappe deinstallieren"
echo ""

# Datenordner merken, bevor die Einstellungen weg sind
DATEN="$(defaults read "$BUNDLE_ID" datenOrdnerPfad 2>/dev/null || echo "$HOME/Documents/Finanzmappe")"

osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
pkill -x Finanzmappe >/dev/null 2>&1 || true
sleep 1

echo "▸ Entferne App, Einstellungen, Autostart und Freigaben …"
for APP in "/Applications/Finanzmappe.app" "$HOME/Applications/Finanzmappe.app"; do
    rm -rf "$APP" "$APP.weg"
done
# Aufgehobene Vorversion (seit 3.2.5 als Zip, früher als „Vorherige Version.app“) liegt hier mit drin.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u "$HOME/Library/Application Support/Finanzmappe/Vorherige Version.app" >/dev/null 2>&1 || true
rm -rf "$HOME/Library/Application Support/Finanzmappe"
defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
rm -f  "$HOME/Library/Preferences/$BUNDLE_ID.plist"
rm -rf "$HOME/Library/Caches/$BUNDLE_ID"
rm -rf "$HOME/Library/HTTPStorages/$BUNDLE_ID" "$HOME/Library/HTTPStorages/$BUNDLE_ID.binarycookies"
rm -rf "$HOME/Library/Saved Application State/$BUNDLE_ID.savedState"
tccutil reset All "$BUNDLE_ID" >/dev/null 2>&1 || true
launchctl remove "$BUNDLE_ID" >/dev/null 2>&1 || true

if [ -f "$DATEN/Finanzmappe.json" ]; then
    echo ""
    read -r -p "Auch deine Finanzdaten und Sicherungen in $DATEN löschen? (j/n) " antwort
    if [[ "$antwort" == "j" || "$antwort" == "J" ]]; then
        rm -f "$DATEN/Finanzmappe.json"
        rm -rf "$DATEN/Sicherungen"
        rm -f "$DATEN/.DS_Store"
        rmdir "$DATEN" 2>/dev/null || true
        echo "  Finanzdaten gelöscht."
    else
        echo "  Deine Finanzdaten bleiben in $DATEN."
    fi
fi

echo ""
echo "✓ Finanzmappe ist vollständig entfernt."
echo ""

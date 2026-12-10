#!/bin/zsh
# Baut die App für Apple TV und iPhone als Archiv und lädt sie zu TestFlight hoch.
# Aufruf aus dem Repo: apple/scripts/testflight.sh [tvos|ios]   (ohne Angabe beide)
# Braucht: in Xcode angemeldeten Apple-Account, Team in apple/Lokal.xcconfig,
# App in App Store Connect mit Kennung de.rueckborn.wattbuch.
set -euo pipefail
cd "${0:A:h}/.."

bau="${TMPDIR:-/tmp}/wattbuch-testflight"
nummer="$(date +%y%m%d%H%M)"   # Build-Nummer steigt mit jedem Hochladen
mkdir -p "$bau"

cat > "$bau/export.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>uploadSymbols</key><true/>
</dict>
</plist>
EOF

ziele=($@); (( $#ziele )) || ziele=(tvos ios)
for plattform in $ziele; do
	case $plattform in
		tvos) ziel='generic/platform=tvOS' ;;
		ios) ziel='generic/platform=iOS' ;;
		*) echo "unbekannt: $plattform"; exit 1 ;;
	esac
	archiv="$bau/Wattbuch-$plattform-$nummer.xcarchive"
	echo "== $plattform, Build $nummer"
	xcodebuild -project Wattbuch.xcodeproj -scheme Wattbuch -configuration Release \
		-destination "$ziel" -archivePath "$archiv" -allowProvisioningUpdates \
		CURRENT_PROJECT_VERSION="$nummer" archive -quiet
	xcodebuild -exportArchive -archivePath "$archiv" -exportPath "$bau/export-$plattform" \
		-exportOptionsPlist "$bau/export.plist" -allowProvisioningUpdates
done

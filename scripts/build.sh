#!/bin/zsh
# Builds Parley.app. Usage: scripts/build.sh [debug|release] [--install] [--run]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=${1:-release}
[[ "$CONFIG" == --* ]] && CONFIG=release
swift build -c "$CONFIG"
BIN=$(swift build -c "$CONFIG" --show-bin-path)
APP=build/Parley.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Parley" "$APP/Contents/MacOS/Parley"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Copy SwiftPM resource bundles (WhisperKit tokenizers etc.)
for b in "$BIN"/*.bundle(N); do cp -R "$b" "$APP/Contents/Resources/"; done

# Apache-2.0 and MIT require shipping the license (and NOTICE) texts with the binary.
LICENSES="$APP/Contents/Resources/ThirdPartyLicenses.txt"
{
  cat THIRD_PARTY_NOTICES.md
  print "\n\n================================================================\nFull license texts\n================================================================"
  for dep in .build/checkouts/*(/N); do
    for f in "$dep"/(LICENSE|LICENSE.txt|LICENSE.md|NOTICE|NOTICE.txt)(N); do
      print "\n\n---------------- ${dep:t}: ${f:t} ----------------\n"
      cat "$f"
    done
  done
} > "$LICENSES"

# Sign with a stable identity so macOS keeps Accessibility permission between builds.
# Uses the certificate named in PARLEY_SIGN_IDENTITY if set, otherwise a self-signed "Parley Local" certificate
# (it shows as "not trusted", which is fine for local signing), then any Apple development certificate, then ad-hoc.
CERT_NAME=${PARLEY_SIGN_IDENTITY:-Parley Local}
IDENTITY=$(security find-identity -p codesigning 2>/dev/null | grep -m1 -F "\"$CERT_NAME\"" | awk '{print $2}' || true)
[[ -z "$IDENTITY" ]] && IDENTITY=$(security find-identity -p codesigning -v 2>/dev/null | grep -m1 -E 'Apple Development|Developer ID' | awk '{print $2}' || true)
codesign --force --deep --options runtime --entitlements Resources/Parley.entitlements --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"

if [[ " $* " == *" --install "* ]]; then
  pkill -x Parley 2>/dev/null || true
  rm -rf /Applications/Parley.app && cp -R "$APP" /Applications/
  APP=/Applications/Parley.app
  echo "Installed to $APP"
fi
if [[ " $* " == *" --run "* ]]; then
  pkill -x Parley 2>/dev/null || true
  open "$APP"
fi

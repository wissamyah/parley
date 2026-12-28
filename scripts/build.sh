#!/bin/zsh
# Builds Parley.app. Usage: scripts/build.sh [debug|release] [--install] [--run]
#
#   PARLEY_SIGN_IDENTITY   Name of the certificate to sign with. "-" signs without one.
#   PARLEY_DOWNLOAD=1      For sharing: no folder names of this Mac inside. Used by make-dmg.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=${1:-release}
[[ "$CONFIG" == --* ]] && CONFIG=release
FLAGS=(-c "$CONFIG")
[[ "${PARLEY_DOWNLOAD:-0}" == 1 ]] && FLAGS+=(-Xswiftc -file-prefix-map -Xswiftc "$PWD=." -debug-info-format none)
swift build "${FLAGS[@]}"
BIN=$(swift build "${FLAGS[@]}" --show-bin-path)
APP=build/Parley.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
EXE="$APP/Contents/MacOS/Parley"
cp "$BIN/Parley" "$EXE"
[[ "${PARLEY_DOWNLOAD:-0}" == 1 ]] && strip -Sx "$EXE"

# Part of the Swift library that comes with macOS 26 but not with earlier versions, so the app brings its own copy.
# It keeps Apple's signature. Signed again, macOS would refuse to load it.
if otool -L "$EXE" | grep -q '@rpath/libswiftCompatibilitySpan.dylib'; then
  SPAN=$(ls "$(dirname "$(xcrun --find swiftc)")"/../lib/swift-*/macosx/libswiftCompatibilitySpan.dylib | tail -1)
  mkdir -p "$APP/Contents/Frameworks"
  cp "$SPAN" "$APP/Contents/Frameworks/"
  for p in $(otool -l "$EXE" | awk '/LC_RPATH/ {f=1} f && / path / {print $2; f=0}' | grep Toolchains || true); do
    install_name_tool -delete_rpath "$p" "$EXE" 2>/dev/null
  done
  install_name_tool -add_rpath @executable_path/../Frameworks "$EXE" 2>/dev/null
fi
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
if [[ "$CERT_NAME" == "-" ]]; then
  IDENTITY=-
else
  IDENTITY=$(security find-identity -p codesigning 2>/dev/null | grep -m1 -F "\"$CERT_NAME\"" | awk '{print $2}' || true)
  [[ -z "$IDENTITY" ]] && IDENTITY=$(security find-identity -p codesigning -v 2>/dev/null | grep -m1 -E 'Apple Development|Developer ID' | awk '{print $2}' || true)
fi
codesign --force --options runtime --entitlements Resources/Parley.entitlements --sign "${IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
"$EXE" --version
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

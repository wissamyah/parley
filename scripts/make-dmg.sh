#!/bin/zsh
# Builds build/Parley.dmg for sharing, with a checksum beside it. Usage: scripts/make-dmg.sh
# The name is the same for every version, so that one link always leads to the newest.
set -euo pipefail
cd "$(dirname "$0")/.."

# Without a Developer ID, no certificate is better than a personal one, which holds a name.
export PARLEY_SIGN_IDENTITY=- PARLEY_DOWNLOAD=1
scripts/build.sh release

APP=build/Parley.app
IMAGE=build/Parley.dmg
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

# Nothing about the computer it was built on belongs in a public file. With Xcode 26 or earlier this also means
# that the app looks for its resources in the build folder, and stops working on other Macs.
if grep -rqaF "$HOME" "$APP"; then
  echo "The app contains the path of your home folder. Build it with Xcode 27 or later:" >&2
  grep -rlaF "$HOME" "$APP" >&2
  exit 1
fi

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<'TEXT'
Parley needs a Mac with Apple silicon (M1 or later) and macOS 14 or later.

1. Drag Parley onto Applications.
2. Open it. macOS says it cannot check the app, because it was not notarized by Apple.
   Choose Done.
3. Open System Settings, Privacy & Security. Near the bottom, choose Open Anyway.

You only do this once for each version. If you would rather not, build it yourself
from the source. That takes one command.
TEXT
rm -f "$IMAGE" "$IMAGE.sha256"
hdiutil create -quiet -volname "Parley $VERSION" -srcfolder "$STAGE" -format ULFO -ov "$IMAGE"
(cd build && shasum -a 256 Parley.dmg > Parley.dmg.sha256)
echo "Built $IMAGE"

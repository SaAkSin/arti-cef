#!/bin/sh
# Builds a program with a browser, and puts Chromium next to it.
# Usage: ARTI_STUDIO=<folder of the sources of Arti Studio> scripts/build.sh examples/browser/Browser.dpr
# It ends up in build/Browser.app on macOS, and in build/Browser on Linux. The IDE builds programs
# itself, and then needs only scripts/cef.sh. UNIT_PATHS can have more options such as -Fufolder.
set -e
if [ $# -ne 1 ] || [ ! -f "$1" ]; then
  echo "Usage: $0 <program.dpr>" >&2
  exit 2
fi
PROGRAM=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$(dirname "$0")/.."
if [ ! -f "$ARTI_STUDIO/src/vcl/Vcl.Forms.pas" ]; then
  echo "Set ARTI_STUDIO to the folder of the sources of Arti Studio." >&2
  exit 2
fi
NAME=$(basename "$PROGRAM" .dpr)
UNITS=build/units/$NAME
if [ "$(uname -s)" = Darwin ]; then
  TARGET=build/$NAME.app
  FOLDER=$TARGET/Contents/MacOS
else
  TARGET=build/$NAME
  FOLDER=$TARGET
fi
rm -rf "$UNITS"
mkdir -p "$UNITS" "$FOLDER"
LNET=$ARTI_STUDIO/src/lnet/src
[ -d "$LNET" ] || LNET=$ARTI_STUDIO/src/vcl/lnet
PACKAGE_PATHS="-Fusrc -Fisrc -Fu$ARTI_STUDIO/src/vcl -Fu$LNET
  -Fi$LNET $UNIT_PATHS"
. scripts/fpc.sh
compile -v0e -gl "-Fu$(dirname "$PROGRAM")" "-FU$UNITS" "-o$FOLDER/$NAME" "$PROGRAM"
if [ "$(uname -s)" = Darwin ]; then
  cat > "$TARGET/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>studio.arti.$NAME</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
fi
scripts/cef.sh "$TARGET"

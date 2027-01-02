#!/bin/sh
# Puts the Chromium Embedded Framework next to a program, which cannot show a page without it.
# Usage: scripts/cef.sh build/Browser.app      on macOS, after the program has been built
#        scripts/cef.sh build                  on Linux, the folder of the program
# It also adds the helper that Chromium starts for its own processes. On macOS that is five programs,
# and the script signs them. The IDE keeps all of this when it builds the program again.
#
# The framework is more than 100 MB to download. It is kept in build/cef. Set CEF_ARCHIVE to a
# file that is there already, SIGN_IDENTITY to sign with a certificate, and CEF_HELPER to a helper
# of your own. Set CEF_MAC_TARGET for a fresh cross-compiled app (see README).
set -e
if [ $# -ne 1 ] || [ ! -d "$1" ]; then
  echo "Usage: $0 <program.app, or the folder of the program on Linux>" >&2
  exit 2
fi
if [ -n "$CEF_MAC_TARGET" ] && [ -L "${1%/}" ]; then
  echo 'Use a real app folder.' >&2
  exit 2
fi
TARGET=$(cd "$1" && pwd -P)
cd "$(dirname "$0")/.."
# The version that the units were made for. src/uCEFVersion.inc has its numbers, and
# https://cef-builds.spotifycdn.com/index.html the whole name.
VERSION='158.0.7+g8900448+chromium-158.0.8127.108'
case $(uname -s)-$(uname -m) in
  Darwin-arm64) PLATFORM=macosarm64 ;;
  Darwin-*) PLATFORM=macosx64 ;;
  Linux-aarch64) PLATFORM=linuxarm64 ;;
  Linux-*) PLATFORM=linux64 ;;
  *)
    echo "There is no CEF for this system here." >&2
    exit 1
    ;;
esac
FRAMEWORK='Chromium Embedded Framework.framework'
if [ -n "$CEF_MAC_TARGET" ]; then
  . scripts/mac-target.sh
  prepare_mac_target
fi
NAME=cef_binary_${VERSION}_${PLATFORM}_minimal
CEF=build/cef/$NAME
if [ -n "$CEF_MAC_TARGET" ]; then
  extract_mac_target
elif [ -n "$CEF_ARCHIVE" ]; then
  # An archive that was named is unpacked each time, so that an older copy is not taken for it.
  mkdir -p build/cef
  STAGE=$(mktemp -d build/cef/.named.XXXXXXXX)
  trap 'rm -rf -- "$STAGE"' EXIT
  tar -xjf "$CEF_ARCHIVE" -C "$STAGE"
  CEF="$STAGE/$NAME"
elif [ ! -d "$CEF/Release" ]; then
  mkdir -p build/cef
  CEF_ARCHIVE=build/cef/$NAME.tar.bz2
  URL=https://cef-builds.spotifycdn.com/$(echo "$NAME" | sed 's/+/%2B/g').tar.bz2
  curl -fL --retry 3 -o "$CEF_ARCHIVE" "$URL"
  if command -v sha1sum > /dev/null; then SUM=sha1sum; else SUM='shasum -a 1'; fi
  if [ "$($SUM "$CEF_ARCHIVE" | cut -d ' ' -f 1)" != "$(curl -fsL "$URL.sha1")" ]; then
    echo "The download of CEF is damaged." >&2
    rm -f "$CEF_ARCHIVE"
    exit 1
  fi
  tar -xjf "$CEF_ARCHIVE" -C build/cef
fi

# The licenses of CEF and of what Chromium is made of
licenses() {
  mkdir -p "$1"
  cp "$CEF/LICENSE.txt" "$1/LICENSE-CEF.txt"
  [ ! -f "$CEF/CREDITS.html" ] || cp "$CEF/CREDITS.html" "$1/CREDITS-CEF.html"
}

# Chromium starts it for its own processes.
if [ -z "$CEF_HELPER" ]; then
  PACKAGE_PATHS='-Fusrc -Fisrc'
  . scripts/fpc.sh
  rm -rf build/helper
  mkdir -p build/helper
  compile -v0e -Xs -XX -CX -FUbuild/helper -obuild/helper/CefHelper helper/CefHelper.dpr
  CEF_HELPER=build/helper/CefHelper
fi

if [ "$(uname -s)" = Linux ]; then
  cp -R "$CEF/Release/." "$CEF/Resources/." "$TARGET/"
  # More than a gigabyte of it is for debugging.
  if command -v strip > /dev/null; then
    strip --strip-debug "$TARGET/libcef.so"
  fi
  cp "$CEF_HELPER" "$TARGET/CefHelper"
  licenses "$TARGET"
  echo "$TARGET"
  exit 0
fi

PROGRAM=$(basename "$TARGET" .app)
IDENTIFIER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$TARGET/Contents/Info.plist")
mkdir -p "$TARGET/Contents/Frameworks"
if [ -n "$CEF_MAC_TARGET" ]; then
  target_absent "$TARGET/Contents/Frameworks/$FRAMEWORK"
  mv "$CEF/Release/$FRAMEWORK" "$TARGET/Contents/Frameworks/"
else
  rm -rf "$TARGET/Contents/Frameworks/$FRAMEWORK"
  cp -R "$CEF/Release/$FRAMEWORK" "$TARGET/Contents/Frameworks/"
fi
licenses "$TARGET/Contents/Resources"
for KIND in '' ' (GPU)' ' (Renderer)' ' (Plugin)' ' (Alerts)'; do
  HELPER="$PROGRAM Helper$KIND"
  BUNDLE="$TARGET/Contents/Frameworks/$HELPER.app"
  ID=$(echo "$KIND" | tr -d ' ()' | tr '[:upper:]' '[:lower:]')
  if [ -n "$CEF_MAC_TARGET" ]; then target_absent "$BUNDLE"; else rm -rf "$BUNDLE"; fi
  mkdir -p "$BUNDLE/Contents/MacOS"
  cp "$CEF_HELPER" "$BUNDLE/Contents/MacOS/$HELPER"
  cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$HELPER</string>
  <key>CFBundleIdentifier</key><string>$IDENTIFIER.helper${ID:+.$ID}</string>
  <key>CFBundleName</key><string>$HELPER</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
  codesign --force --sign "${SIGN_IDENTITY:--}" "$BUNDLE"
done
codesign --force --sign "${SIGN_IDENTITY:--}" "$TARGET/Contents/Frameworks/$FRAMEWORK"
codesign --force --sign "${SIGN_IDENTITY:--}" "$TARGET"
echo "$TARGET"

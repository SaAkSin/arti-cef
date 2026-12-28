#!/bin/sh
# Test both CPU selections offline without inspecting or changing a user's app.
set -eu
[ "$(uname -s)" = Darwin ] || exit 0
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /private/tmp/arti-cef-check.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
app="$tmp/Test Program.app"
contents="$app/Contents"
main="$contents/MacOS/Test Program"
mkdir -p "$contents/MacOS" "$contents/Frameworks"
cat > "$contents/Info.plist" <<'END'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Test Program</string>
<key>CFBundleIdentifier</key><string>studio.arti.test</string>
</dict></plist>
END
export CEF_ARCHIVE="$tmp/invalid.tar.bz2"
printf 'not a CEF archive' > "$CEF_ARCHIVE"
for arch in x86_64 arm64; do
  echo 'int main(void) {return 0;}' | xcrun clang -target "$arch-apple-macos13" -x c - -o "$tmp/$arch"
done

reject() {
  code=0
  CEF_MAC_TARGET="$1" CEF_HELPER="$2" scripts/cef.sh "$app" >"$tmp/result" 2>&1 || code=$?
  if [ "$code" != 2 ] || ! grep -Fq "$3" "$tmp/result"; then
    cat "$tmp/result" >&2
    exit 1
  fi
  [ -z "$(find "$tmp" -name '.arti-cef-target.*')" ]
  [ ! -e "$contents/Frameworks/Chromium Embedded Framework.framework" ]
  [ "$(cat "$CEF_ARCHIVE")" = 'not a CEF archive' ]
}

reject sparc '' 'No pinned CEF'
for arch in arm64 x86_64; do
  if [ "$arch" = arm64 ]; then other=x86_64; else other=arm64; fi
  cp "$tmp/$other" "$main"
  reject "$arch" "$tmp/$arch" "Expected $arch executable"
  cp "$tmp/$arch" "$main"
  reject "$arch" '' 'Set CEF_HELPER'
  reject "$arch" "$tmp/$other" "Expected $arch executable"
  ln -s "$tmp/$arch" "$tmp/link"
  reject "$arch" "$tmp/link" "Expected $arch executable"
  unlink "$tmp/link"
  ln -s "$tmp" "$contents/Resources"
  reject "$arch" "$tmp/$arch" 'Refusing symbolic link'
  unlink "$contents/Resources"
  existing="$contents/Frameworks/Test Program Helper (GPU).app"
  echo 'keep' > "$existing"
  reject "$arch" "$tmp/$arch" 'Refusing to replace'
  [ "$(cat "$existing")" = keep ]
  unlink "$existing"
  reject "$arch" "$tmp/$arch" 'SHA-256 mismatch'
  cmp "$tmp/$arch" "$main"
  echo "PASS  $arch target requires matching main, helper, real paths, fresh bundle and pinned CEF"
done

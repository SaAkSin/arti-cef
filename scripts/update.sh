#!/bin/sh
# Replaces src with a version of CEF4Delphi.
# Usage: scripts/update.sh <commit or tag of CEF4Delphi>
# Then look at the changes with git diff, set VERSION in scripts/cef.sh to the version of
# src/uCEFVersion.inc, refresh the matching macOS SHA-256 pins in scripts/mac-target.sh,
# run tests/run.sh, and compare packages/CEF4Delphi.dpk with the units. When
# arti.patch no longer fits, look at each change again.
# After a change in src: scripts/update.sh --patch <commit> writes arti.patch anew.
set -e
MAKE_PATCH=
if [ "$1" = --patch ]; then
  MAKE_PATCH=1
  shift
fi
if [ $# -ne 1 ]; then
  echo "Usage: $0 [--patch] <commit or tag of CEF4Delphi>" >&2
  exit 2
fi
VERSION=$1
cd "$(dirname "$0")/.."
PATCH=$(pwd)/scripts/arti.patch
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
trap 'exit 1' HUP INT TERM
curl -fsSL -o "$WORK/cef.tar.gz" \
  "https://codeload.github.com/salvadordf/CEF4Delphi/tar.gz/$VERSION"
mkdir "$WORK/cef"
tar -xzf "$WORK/cef.tar.gz" -C "$WORK/cef" --strip-components=1
FROM=$WORK/cef/source
mkdir -p "$WORK/new/src"
cp "$FROM/cef.inc" "$WORK/new/src/"
cp "$FROM/uCEFVersion.inc" "$WORK/new/src/"
# Free Pascal finds a unit in small letters whatever a program calls it.
for file in "$FROM"/*.pas; do
  cp "$file" "$WORK/new/src/$(basename "$file" | tr '[:upper:]' '[:lower:]')"
done
# For FireMonkey, for Windows, and for the widget sets of Lazarus
rm "$WORK/new/src"/uceffmx*.pas
for unit in uceflazaruscocoa uceflinuxeventpipe uceflinuxfunctions uceflinuxosrimehandler \
  ucefmacoscustomcocoatimer ucefmacosinterfaces ucefdraganddropmgr ucefoledraganddrop \
  ucefosrimehandler; do
  rm -f "$WORK/new/src/$unit.pas"
done
if [ -n "$MAKE_PATCH" ]; then
  mkdir "$WORK/a" "$WORK/b"
  mv "$WORK/new/src" "$WORK/a/src"
  cp -R src "$WORK/b/src"
  # The units that are only here stay as they are.
  rm "$WORK/b/src"/ucefarti*.pas
  (cd "$WORK" && git diff --no-index --no-renames --no-color --no-ext-diff --src-prefix= \
    --dst-prefix= a/src b/src > "$PATCH") || true
  echo "$PATCH has the changes to CEF4Delphi $VERSION."
  exit 0
fi
(cd "$WORK/new" && GIT_CEILING_DIRECTORIES="$WORK" git apply --whitespace=nowarn "$PATCH")
cp src/ucefarti*.pas "$WORK/new/src/"
rm -rf src
mv "$WORK/new/src" src
cp "$WORK/cef/packages/res/chromium.dcr" design/chromium.dcr
cp "$WORK/cef/LICENSE.md" LICENSE.md
echo "src has CEF4Delphi $VERSION."

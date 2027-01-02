#!/bin/bash
# 빌드한 Mac용 CEF를 공식 minimal 아카이브와 같은 모양으로 묶는다. scripts/cef.sh에 CEF_ARCHIVE로 지정한다.
# 사용: engine/package.sh <작업 폴더> <mac-arm64|mac-x64> <결과 폴더>
set -e
[ $# -eq 3 ] || { sed -n '2,3s/^# //p' "$0"; exit 2; }
case $2 in
  mac-arm64) OUT=Arti_mac_arm64 PLATFORM=macosarm64 ARCH=arm64 ;;
  mac-x64) OUT=Arti_mac_x64 PLATFORM=macosx64 ARCH=x86_64 ;;
  *) echo "모르는 대상: $2" >&2; exit 2 ;;
esac
VERSION=$(sed -n "s/^VERSION='\(.*\)'$/\1/p" "$(dirname "$0")/../scripts/cef.sh")
FRAMEWORK='Chromium Embedded Framework'
S=$1/src/chromium/src; F="$S/out/$OUT/$FRAMEWORK.framework/Versions/A"
mkdir -p "$3"; D=$(cd "$3" && pwd -P)
NAME=cef_binary_${VERSION}_${PLATFORM}_minimal; ARCHIVE=$D/$NAME-arti.tar.bz2
[ ! -e "$ARCHIVE" ] || { echo "이미 있음: $ARCHIVE" >&2; exit 2; }
lipo "$F/$FRAMEWORK" -verify_arch $ARCH
STAGE=$(mktemp -d "$D/.stage.XXXXXXXX"); trap 'rm -rf -- "$STAGE"' EXIT
T="$STAGE/$NAME/Release/$FRAMEWORK.framework"; mkdir -p "$T"
# 공식 아카이브의 프레임워크에는 Versions 폴더가 없다
cp -R "$F/$FRAMEWORK" "$F/Libraries" "$F/Resources" "$T/"
cp "$S/cef/LICENSE.txt" "$STAGE/$NAME/"
cp "$S/out/$OUT/gen/components/resources/about_credits.html" "$STAGE/$NAME/CREDITS.html"
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 -cjf "$STAGE/a" -C "$STAGE" "$NAME"
mv "$STAGE/a" "$ARCHIVE"
shasum -a 256 "$ARCHIVE"

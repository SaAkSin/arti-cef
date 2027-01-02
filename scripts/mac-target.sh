# Sourced by cef.sh only for a fresh app built for an explicit Mac CPU.
# Never let the build host's framework or helper leak into a cross build.
target_error() {
  printf '%s\n' "$1" >&2
  exit 2
}

target_executable() {
  if [ ! -f "$1" ] || [ -L "$1" ] || [ ! -x "$1" ] ||
     ! /usr/bin/lipo "$1" -verify_arch "$CEF_MAC_TARGET" >/dev/null 2>&1; then
    target_error "Expected $CEF_MAC_TARGET executable: $1"
  fi
}

target_absent() {
  if [ -e "$1" ] || [ -L "$1" ]; then
    target_error "Refusing to replace $1"
  fi
}

prepare_mac_target() {
  [ "$(uname -s)" = Darwin ] || target_error 'CEF_MAC_TARGET requires macOS.'
  case "$VERSION/$CEF_MAC_TARGET" in
    158.0.7+g8900448+chromium-158.0.8127.108/arm64)
      PLATFORM=macosarm64
      DIGEST=45a375d112040bd5b1aa38df1dedb6152b5bc44fd5cf5ee5fca85a3050aa7647
      # engine/package.sh로 묶은 엔진. CEF_ARCHIVE로 지정할 때만 받는다.
      ENGINE=fcc5389c6d8a90e474dc17422b03baea29879185a5179bc172f9a6df66c402bd ;;
    158.0.7+g8900448+chromium-158.0.8127.108/x86_64)
      PLATFORM=macosx64
      DIGEST=6f1e4bd48023e639dbdca3fa16beaffcefe2903fdace7cb45a1e5a0a7295acd8
      ENGINE= ;;
    *) target_error 'No pinned CEF release for this macOS version and CPU.' ;;
  esac
  PROGRAM=$(basename "$TARGET" .app)
  case "$PROGRAM" in ''|*[!a-zA-Z0-9._\ -]*) target_error 'Unsupported program name.' ;; esac
  [ "$(basename "$TARGET")" = "$PROGRAM.app" ] || target_error 'Expected an app bundle.'
  CONTENTS="$TARGET/Contents"
  for ENTRY in "$CONTENTS" "$CONTENTS/Info.plist" "$CONTENTS/MacOS" \
      "$CONTENTS/Frameworks" "$CONTENTS/Resources"; do
    [ ! -L "$ENTRY" ] || target_error "Refusing symbolic link: $ENTRY"
  done
  [ -f "$CONTENTS/Info.plist" ] &&
    [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$CONTENTS/Info.plist")" = "$PROGRAM" ] ||
      target_error 'Bundle executable mismatch.'
  case "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$CONTENTS/Info.plist")" in
    ''|*[!a-zA-Z0-9.-]*) target_error 'Invalid bundle identifier.' ;;
  esac
  target_executable "$CONTENTS/MacOS/$PROGRAM"
  [ -n "$CEF_HELPER" ] || target_error 'Set CEF_HELPER to the matching helper executable.'
  target_executable "$CEF_HELPER"
  target_absent "$CONTENTS/Frameworks/$FRAMEWORK"
  target_absent "$CONTENTS/Resources/LICENSE-CEF.txt"
  target_absent "$CONTENTS/Resources/CREDITS-CEF.html"
  for KIND in '' ' (GPU)' ' (Renderer)' ' (Plugin)' ' (Alerts)'; do
    target_absent "$CONTENTS/Frameworks/$PROGRAM Helper$KIND.app"
  done
}

extract_mac_target() {
  STAGE=$(mktemp -d "$(dirname "$TARGET")/.arti-cef-target.XXXXXXXX")
  trap 'rm -rf -- "$STAGE"' EXIT
  CEF="$STAGE/$NAME"
  ARCHIVE="$STAGE/cef.tar.bz2"
  if [ -n "$CEF_ARCHIVE" ]; then
    [ -f "$CEF_ARCHIVE" ] && [ ! -L "$CEF_ARCHIVE" ] || target_error 'Expected a regular CEF archive.'
    /bin/cp -c "$CEF_ARCHIVE" "$ARCHIVE" 2>/dev/null || /bin/cp "$CEF_ARCHIVE" "$ARCHIVE"
  else
    ENGINE=
    URL=https://cef-builds.spotifycdn.com/$(echo "$NAME" | sed 's/+/%2B/g').tar.bz2
    curl -qfsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$ARCHIVE" "$URL"
  fi
  SUM=$(/usr/bin/shasum -a 256 < "$ARCHIVE" | cut -d ' ' -f 1)
  [ -z "$ENGINE" ] || [ "$SUM" != "$ENGINE" ] || DIGEST=$ENGINE
  [ "$SUM" = "$DIGEST" ] ||
    target_error "CEF archive SHA-256 mismatch for $PLATFORM."
  tar -xjf "$ARCHIVE" -C "$STAGE" "$NAME/Release/$FRAMEWORK" "$NAME/LICENSE.txt" "$NAME/CREDITS.html"
  rm -f "$ARCHIVE"
  FRAME="$CEF/Release/$FRAMEWORK"
  target_executable "$FRAME/Chromium Embedded Framework"
  for LIB in libcef_sandbox libvk_swiftshader libvulkan; do
    target_executable "$FRAME/Libraries/$LIB.dylib"
  done
  printf 'Verified CEF %s %s %s\n' "$VERSION" "$PLATFORM" "$DIGEST"
}

# Finds Free Pascal 3.2.4 and defines compile. Source this from the root of the repository.
#
# Follow Arti Studio on macOS, including its Intel toolchain installed by setup-fpc.sh.
# FPC overrides the choice.
if [ -z "$FPC" ] && [ "$(uname -s)" = Darwin ]; then
  FPC=fpc
  case $(uname -m) in
    arm64) compiler=ppca64 ;;
    *) compiler=ppcx64 ;;
  esac
  for prefix in "$ARTI_FPC_PREFIX" /opt/homebrew/opt/fpc /usr/local/opt/fpc "$HOME/.arti-studio/fpc"; do
    if [ -n "$prefix" ] && [ -x "$prefix/bin/$compiler" ]; then
      FPC_PREFIX=$prefix
      break
    fi
  done
fi

FPC=${FPC:-fpc}

if [ -n "$FPC_PREFIX" ]; then
  case $(uname -m) in
    arm64) FPC="$FPC_PREFIX/bin/ppca64" FPC_CPU=aarch64 ;;
    *) FPC="$FPC_PREFIX/bin/ppcx64" FPC_CPU=x86_64 ;;
  esac
  FPC_UNITS="$FPC_PREFIX/lib/fpc/$("$FPC" -iV)/units/$FPC_CPU-darwin"
fi

# With the options of Arti Studio. PACKAGE_PATHS has the folders of the units.
compile() {
  if [ -n "$FPC_PREFIX" ]; then
    # -n: the global configuration may belong to another version.
    set -- -n "-Fu$FPC_UNITS/rtl" "-Fu$FPC_UNITS/*" "-FD$FPC_PREFIX/bin" \
      "-XR$(xcrun --show-sdk-path)" -WM11.0 "$@"
  fi
  # shellcheck disable=SC2086
  "$FPC" -Mdelphi -Facthreads -Fcutf8 -FNVcl $PACKAGE_PATHS -O2 -vew "$@"
}

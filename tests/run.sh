#!/bin/sh
# Compiles all units with the options of Arti Studio, and runs the tests that need no Chromium.
# Usage: ARTI_STUDIO=<folder of the sources of Arti Studio> tests/run.sh
# Set FPC to the compiler to choose another one. tests/run-browser.sh has the tests with Chromium.
set -e
cd "$(dirname "$0")/.."
if [ ! -f "$ARTI_STUDIO/src/vcl/Vcl.Forms.pas" ]; then
  echo "Set ARTI_STUDIO to the folder of the sources of Arti Studio." >&2
  exit 2
fi
LNET=$ARTI_STUDIO/src/lnet/src
[ -d "$LNET" ] || LNET=$ARTI_STUDIO/src/vcl/lnet
VCL="-Fu$ARTI_STUDIO/src/vcl -Fu$LNET -Fi$LNET"
. scripts/fpc.sh
OUT=build/tests
rm -rf "$OUT"
mkdir -p "$OUT/helper" "$OUT/design"
PACKAGE_PATHS="-dVCL_HEADLESS -Fusrc -Fisrc $VCL"
# A program that uses every unit, so that none is forgotten
{
  echo 'program AllUnits;'
  echo 'uses'
  find src -name '*.pas' | sort | sed 's|.*/||; s|\.pas$||; $!s|$|,|; $s|$|;|'
  echo 'begin'
  echo 'end.'
} > "$OUT/AllUnits.dpr"
compile -v0e "-FU$OUT" "-FE$OUT" "$OUT/AllUnits.dpr"
"$OUT/AllUnits"
# The package for the palette has to name every unit.
sed -n "s|.* in '\.\./\(.*\)'.*|\1|p" packages/CEF4Delphi.dpk | sort > "$OUT/listed"
find src design -name '*.pas' | sort > "$OUT/found"
diff "$OUT/listed" "$OUT/found"
compile -v0e -gl "-FU$OUT" "-FE$OUT" tests/CefTests.dpr
"$OUT/CefTests"
# The helper has to do without the VCL.
PACKAGE_PATHS='-Fusrc -Fisrc'
compile -v0e "-FU$OUT/helper" "-FE$OUT/helper" helper/CefHelper.dpr
# The example, without the headless VCL
mkdir -p "$OUT/example"
PACKAGE_PATHS="-Fusrc -Fisrc $VCL -Fuexamples/browser"
compile -v0e "-FU$OUT/example" "-FE$OUT/example" examples/browser/Browser.dpr
PACKAGE_PATHS="-dVCL_HEADLESS -Fusrc -Fisrc -Fudesign $VCL -Fu$ARTI_STUDIO/src/ide
  -Fu$ARTI_STUDIO/src/packages -Fu$ARTI_STUDIO/src/terminal -Fu$ARTI_STUDIO/src/sql
  -Fu$ARTI_STUDIO/src/uml -Fu$ARTI_STUDIO/src/paravel/src -Fu$ARTI_STUDIO/src/mcp/src
  -Fu$ARTI_STUDIO/src/update -Fu$ARTI_STUDIO/src/misihi/tools"
compile -v0e -gl "-FU$OUT/design" "-FE$OUT" tests/DesignTests.dpr
VCL_HEADLESS=1 "$OUT/DesignTests" "$(pwd)/packages/CEF4Delphi.dpk"

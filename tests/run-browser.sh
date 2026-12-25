#!/bin/sh
# Runs the tests with Chromium itself. They open a window for a moment. On Linux without a screen,
# start this with xvfb-run.
# Usage: ARTI_STUDIO=<folder of the sources of Arti Studio> tests/run-browser.sh
set -e
cd "$(dirname "$0")/.."
# It starts Chromium as the example does.
UNIT_PATHS=-Fuexamples/browser scripts/build.sh tests/BrowserTests.dpr
if [ "$(uname -s)" = Darwin ]; then
  PROGRAM=build/BrowserTests.app/Contents/MacOS/BrowserTests
else
  PROGRAM=build/BrowserTests/BrowserTests
fi
"$PROGRAM" "$(pwd)/tests/page.html"

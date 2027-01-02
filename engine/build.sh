#!/bin/bash
# 운영체제의 디코더를 쓰는 CEF를 소스에서 빌드한다. 자세한 것은 engine/README.md에 있다.
# 사용: engine/build.sh <작업 폴더> <mac-arm64|mac-x64|linux-x64|win-x64> [fetch|patch|gen|build|all]
# Mac용은 Mac에서, 리눅스용과 윈도우용은 리눅스(Containerfile)에서 빌드한다. 멈췄다가 다시 실행하면 이어서 한다.
set -e
[ $# -ge 2 ] || { sed -n '2,5s/^# //p' "$0"; exit 2; }
E=$(cd "$(dirname "$0")" && pwd -P); mkdir -p "$1"; R=$(cd "$1" && pwd -P); T=$2; STEP=${3:-all}
BRANCH=8127; CEF=89004482e7003e635a6178275ac8c294c1512103
case $T in
  mac-arm64) CPU=arm64 OUT=Arti_mac_arm64 PGO=mac-arm TARGETS=cef_framework ;;
  mac-x64) CPU=x64 OUT=Arti_mac_x64 PGO=mac TARGETS=cef_framework ;;
  linux-x64) CPU=x64 OUT=Arti_linux_x64 PGO=linux TARGETS=libcef ;;
  win-x64) CPU=x64 OUT=Arti_win_x64 PGO=win64 TARGETS=libcef ;;
  *) echo "모르는 대상: $T" >&2; exit 2 ;;
esac
case $T-$(uname -s) in mac-*-Darwin | linux-*-Linux | win-*-Linux) ;; *) echo "$T용은 이 컴퓨터에서 빌드할 수 없습니다" >&2; exit 2 ;; esac
S=$R/src/chromium/src
export TMPDIR=$R/tmp VPYTHON_VIRTUALENV_ROOT=$R/cache/vpython CIPD_CACHE_DIR=$R/cache/cipd XDG_CACHE_HOME=$R/cache/xdg
export CLANG_MODULE_CACHE_PATH=$R/cache/clang DEPOT_TOOLS_METRICS=0 PATH=$R/depot_tools:$PATH
mkdir -p "$TMPDIR" "$R/src"
# clang-cl은 /w로 시작하는 경로를 옵션으로 읽는다
[ "$T" != win-x64 ] || export TMPDIR=/tmp

fetch() {
  [ -f "$R/automate-git.py" ] || curl -fsSL -o "$R/automate-git.py" https://raw.githubusercontent.com/chromiumembedded/cef/$CEF/tools/automate/automate-git.py
  # 이미 받았으면 소스를 되돌리지 않는다
  [ -f "$R/fetched" ] || { python3 "$R/automate-git.py" --download-dir="$R/src" --depot-tools-dir="$R/depot_tools" --branch=$BRANCH --checkout=$CEF \
    --no-chromium-history --$CPU-build --no-debug-build --no-build --no-distrib; touch "$R/fetched"; }
  [ "$T" != win-x64 ] || [ -f "$R/fetched-win" ] || {
    grep -q target_os "$R/src/chromium/.gclient" || printf "\ntarget_os = ['linux', 'win']\n" >> "$R/src/chromium/.gclient"
    (cd "$R/src/chromium" && DEPOT_TOOLS_WIN_TOOLCHAIN=0 gclient sync --no-history --shallow --nohooks && DEPOT_TOOLS_WIN_TOOLCHAIN=0 gclient runhooks); touch "$R/fetched-win"; }
}

put() { # 폴더, 패치
  if git -C "$1" apply -R --check "$E/patches/$2" 2>/dev/null; then echo "이미 있음: $2"; else git -C "$1" apply "$E/patches/$2"; echo "넣음: $2"; fi
}
patch_() { put "$S" chromium.patch; put "$S/cef" cef.patch; put "$S/third_party/ffmpeg" ffmpeg.patch; }

gen() {
  cd "$S"
  # 공식 빌드에 필요한 최적화 프로파일
  python3 tools/update_pgo_profiles.py --target=$PGO update --gs-url-base=chromium-optimization-profiles/pgo_profiles
  ls v8/tools/builtins-pgo/profiles/*.profile > /dev/null 2>&1 || python3 v8/tools/builtins-pgo/download_profiles.py download --depot-tools third_party/depot_tools
  [ "$T" != linux-x64 ] || ls -d build/linux/debian*amd64-sysroot > /dev/null 2>&1 || python3 build/linux/sysroot_scripts/install-sysroot.py --arch=x64
  [ "$T" != win-x64 ] || [ -f build/win_toolchain.json ] || python3 "$E/win-toolchain.py" "${MSVC_DIR:?MSVC와 Windows SDK가 있는 폴더를 적으세요}" "$S"
  # ThinLTO 링크는 메모리를 많이 쓴다. 동시에 하는 일의 수만 줄이고, 결과물은 같다.
  sed -i.bak -E "s/--thinlto-jobs=(all|[0-9]+)/--thinlto-jobs=${LTO_JOBS:-all}/; s/lldltojobs=(all|[0-9]+)/lldltojobs=${LTO_JOBS:-all}/" build/config/compiler/BUILD.gn && rm -f build/config/compiler/BUILD.gn.bak
  # CEF가 정하는 설정에 args.gn을 더한다
  export GN_DEFINES="$(grep -v '^#' "$E/args.gn" | tr -d '"' | tr '\n' ' ')" CEF_ENABLE_AMD64=1 CEF_ENABLE_ARM64=1
  case $T in mac-*) GN_DEFINES="$GN_DEFINES enable_dsyms=false${METAL_TOOLCHAIN:+ angle_metal_toolchain_dir=$METAL_TOOLCHAIN}" ;;
    linux-*) GN_DEFINES="$GN_DEFINES use_sysroot=true" ;; esac
  mkdir -p "out/$OUT"
  (cd cef/tools && python3 - "$T" "$CPU" <<'P'
import sys
import gn_args
target, cpu = sys.argv[1:]
gn_args.platform = {'mac': 'mac', 'linux': 'linux', 'win': 'windows'}[target.split('-')[0]]
if gn_args.platform == 'windows': gn_args.machine = 'amd64'
print(gn_args.GetConfigFileContents(gn_args.GetAllPlatformConfigs({}, quiet=True)['Release_GN_' + cpu]))
if gn_args.platform == 'windows': print('target_os="win"')
P
  ) > "out/$OUT/args.new"
  cmp -s "out/$OUT/args.new" "out/$OUT/args.gn" || cp "out/$OUT/args.new" "out/$OUT/args.gn"; rm "out/$OUT/args.new"
  gn gen "out/$OUT"
}

build() { cd "$S"; autoninja ${JOBS:+-j $JOBS} -C "out/$OUT" $TARGETS; echo "결과: $S/out/$OUT"; }

case $STEP in
  all) fetch; patch_; gen; build ;;
  fetch | gen | build) $STEP ;;
  patch) patch_ ;;
  *) echo "모르는 단계: $STEP" >&2; exit 2 ;;
esac

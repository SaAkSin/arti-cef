# 운영체제의 디코더를 쓰는 CEF

공식 CEF 158에는 H.264와 AAC 디코더가 없어서 Facebook 같은 사이트의 동영상이 나오지 않습니다. 여기 있는 패치와 스크립트로 CEF를 직접 빌드하면 그래픽 카드와 운영체제에 들어 있는 디코더로 재생합니다. H.264, HEVC, AAC 디코더를 프로그램에 넣지 않습니다. VP9, AV1, Opus처럼 자유롭게 쓸 수 있는 코덱은 공식 CEF와 같이 들어 있습니다.

| | macOS | Windows | 리눅스 |
| --- | --- | --- | --- |
| H.264, HEVC | VideoToolbox | D3D11, 그래픽 카드가 풀지 못하면 Media Foundation의 소프트웨어 디코더 | VA-API(인텔, AMD), NVDEC(NVIDIA) |
| AAC | AudioToolbox | Media Foundation | 시스템의 `libfdk-aac.so.2` |
| AC-3, E-AC-3 | AudioToolbox | Media Foundation(윈도우에 있을 때) | 없음 |

- 리눅스에서 `libfdk-aac.so.2`가 없으면 AAC 소리가 나오지 않습니다. 페이지에는 재생할 수 없는 형식이라고 알립니다.
- Windows 11 24H2부터는 AC-3 디코더가 들어 있지 않습니다. 디코더가 실제로 준비되는 컴퓨터에서만 재생할 수 있는 형식이라고 알립니다.
- Parallels의 가상 그래픽 카드에서는 가로가 4의 배수가 아닌 동영상(854x478, 1918x1078)의 색이 밀립니다. VP9도 같고 `--disable-gpu`에서는 바르게 나옵니다. 실제 그래픽 카드에서도 그런지는 확인하지 못했습니다.
- NVIDIA 디코더는 샌드박스를 둔 별도의 프로세스에서 돕니다.
- WebAudio에서 쓰는 AAC와 `.aac` 파일도 같은 디코더로 재생합니다. WebAudio의 AC-3와 E-AC-3는 지원하지 않습니다.

## 확인한 것

| 대상 | 결과 |
| --- | --- |
| macOS arm64 | H.264, HEVC, VP9, AV1, AAC(5.1, HE-AAC 포함), AC-3, E-AC-3, FLAC, Opus, MP3 재생 |
| macOS x86_64 | 최적화하지 않은 빌드에서 위와 같이 재생. 배포용 설정(PGO, ThinLTO)의 빌드는 아직 확인하지 못함 |
| 리눅스 x86_64, NVIDIA | H.264, HEVC(10비트 4K 포함), VP9, AV1, AAC 재생, 탐색, 동영상 12개 동시 재생 |
| 리눅스 VA-API | 시험할 컴퓨터가 없어 확인하지 못함 |
| Windows 11 x64(Parallels 가상 컴퓨터) | H.264, HEVC(10비트 포함), VP9, AV1, AAC(5.1, HE-AAC, HE-AAC v2 포함), FLAC, Opus, MP3 재생과 탐색. H.264와 HEVC는 소프트웨어 디코더로 재생됨 |
| Windows의 그래픽 카드 디코더, AC-3 | 시험할 컴퓨터가 없어 확인하지 못함 |

소리는 페이지 안의 신호로 쟀습니다. 코덱의 특허 사용료는 이 패키지가 해결하지 않습니다. 배포하기 전에 직접 확인하세요.

## 패치

`patches`의 세 파일은 CEF `8900448`(Chromium 158.0.8127.108)이 자기 패치를 넣은 소스 위에 넣습니다.

- `chromium.patch`: 위의 디코더와, 사이트의 계정 선택 창(FedCM)이 프로그램을 끝내던 문제의 수정
- `cef.patch`: 계정 선택에서 여는 로그인 창
- `ffmpeg.patch`: `.aac` 파일을 읽는 부분. 디코더는 켜지 않습니다.

`patches`에는 NVIDIA의 [nv-codec-headers](https://github.com/FFmpeg/nv-codec-headers)(MIT) 머리 파일이 들어 있습니다.

## 빌드

디스크 200GB와 몇 시간이 필요합니다. Mac용은 Mac에서, 리눅스용과 윈도우용은 리눅스에서 빌드합니다.

```sh
engine/build.sh ~/cef-build mac-arm64     # 또는 mac-x64
```

리눅스에서는 `Containerfile`로 만든 컨테이너 안에서 실행합니다.

```sh
podman build -t arti-cef-build engine
podman run --rm --userns=keep-id --ulimit nofile=65536:65536 --security-opt label=disable \
  -v ~/cef-build:/w -v "$PWD":/arti:ro -w /w -e HOME=/w/home arti-cef-build \
  /arti/engine/build.sh /w linux-x64
```

설정은 `args.gn`에 있습니다. 공식 배포본처럼 `is_official_build`, PGO, ThinLTO를 씁니다. 멈췄다가 다시 실행하면 이어서 합니다.

- `JOBS`: 동시에 컴파일하는 수
- `LTO_JOBS`: 링크할 때 동시에 하는 일의 수. Chromium은 ThinLTO 링크 하나에 macOS 20GB, 리눅스 30GB, 윈도우 45GB를 잡습니다. 메모리가 모자라면 줄입니다.
- `METAL_TOOLCHAIN`: Xcode에 Metal 도구가 없을 때 그 `usr/bin` 폴더의 위치

Mac용은 공식 아카이브와 같은 모양으로 묶어 `CEF_ARCHIVE`로 지정합니다. 지정하지 않으면 공식 CEF를 씁니다.

```sh
engine/package.sh ~/cef-build mac-arm64 ~/cef-dist
CEF_ARCHIVE=~/cef-dist/cef_binary_..._macosarm64_minimal-arti.tar.bz2 scripts/cef.sh build/Browser.app
```

`CEF_MAC_TARGET`을 쓸 때는 SHA-256이 `scripts/mac-target.sh`의 `ENGINE`에 적힌 아카이브만 받습니다. 지금은 arm64만 적혀 있습니다.

윈도우용에는 MSVC와 Windows SDK 10.0.28000이 필요합니다. Microsoft의 사용 조건에 동의한 뒤 [msvc-wine](https://github.com/mstorsjo/msvc-wine)의 `vsdownload.py` 등으로 받고, 그 폴더를 `MSVC_DIR`에 적습니다. `win-toolchain.py`가 Chromium이 쓸 수 있게 꾸밉니다.

CEF의 버전을 올릴 때는 `build.sh`의 `BRANCH`와 `CEF`를 바꾸고 패치가 그대로 들어가는지 봅니다.

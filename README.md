# CEF4Delphi
> 아띠 스튜디오 패키지로 만든 CEF4Delphi. 폼 안에 크로미엄 브라우저를 놓습니다

웹 페이지를 보여 주는 창, 자바스크립트와 주고받기, 화면 밖 그리기(OSR)까지 CEF4Delphi의 컴포넌트를 그대로 씁니다. macOS와 리눅스(X11)에서 동작합니다.

소스는 [CEF4Delphi](https://github.com/salvadordf/CEF4Delphi)의 [3570838](https://github.com/salvadordf/CEF4Delphi/commit/35708383541f369f3a5b19d9e513a109b567a8da)에서 가져왔고, 바꾼 것은 [원본과 다른 점](#원본과-다른-점)에 있습니다. 원본 프로젝트가 만든 공식 패키지는 아닙니다. 자세한 사용법은 [CEF4Delphi 문서](https://www.briskbard.com/index.php?pageid=cef)에 있습니다.

## 설치

아띠 스튜디오에서 프로젝트를 열고 **Project > Manage Packages...**에서 `saaksin/arti-cef`를 찾아 설치합니다. 터미널에서는 이렇게 합니다.

```sh
arti add saaksin/arti-cef
```

폼에 놓고 쓰려면 **Component > Install Packages**의 **Add from GitHub...**에서 `saaksin/arti-cef`를 더합니다. 팔레트에 **Chromium** 쪽과 **Chromium Views Framework** 쪽이 생깁니다.

### 크로미엄 넣기

브라우저의 본체인 CEF 158은 패키지에 들어 있지 않습니다. 프로그램을 한 번 빌드한 뒤 이 패키지의 폴더에서 스크립트를 실행하면, 받아서 프로그램에 넣어 줍니다. 그다음부터는 프로그램을 다시 빌드해도 그대로 있습니다.

```sh
scripts/cef.sh ~/work/build/Browser.app   # macOS: 앱
scripts/cef.sh ~/work/build               # 리눅스: 실행 파일이 있는 폴더
```

내려받는 파일은 수백 MB이고 `build/cef`에 남겨 둡니다. 스크립트는 크로미엄이 자기 일을 나눠 맡기는 보조 프로그램(`helper/CefHelper.dpr`)도 함께 만들어 넣습니다. 보조 프로그램이 없으면 페이지가 나오지 않습니다. macOS에서는 배포할 때 `SIGN_IDENTITY`에 서명 인증서를 적습니다. 적지 않으면 이 컴퓨터에서만 쓸 수 있는 서명을 합니다.

배포하는 프로그램에는 스크립트가 넣은 `LICENSE-CEF.txt`와 `CREDITS-CEF.html`을 남겨 두세요.

공식 CEF에는 H.264와 AAC 디코더가 없어서 나오지 않는 동영상이 많습니다. 운영체제의 디코더로 재생하는 CEF는 [engine](engine/README.md)의 방법으로 직접 빌드합니다.

### 다른 Mac용으로 묶기

다른 CPU를 대상으로 교차 빌드했다면 아래처럼 새 앱에 본체와 같은 CPU의 보조 프로그램과 CEF를 넣습니다. `CEF_MAC_TARGET`에는 `arm64` 또는 `x86_64`를 지정합니다. macOS에서만 사용할 수 있습니다.

```sh
CEF_MAC_TARGET=arm64 CEF_HELPER=/absolute/path/CefHelper \
  scripts/cef.sh /absolute/path/Browser.app
codesign --verify --deep --strict /absolute/path/Browser.app
```

이 명령은 앱과 보조 프로그램의 CPU를 먼저 확인합니다. 내려받은 파일은 [공식 아카이브](https://cef-builds.spotifycdn.com/index.html)의 버전별 SHA-256과 대조합니다. 직접 지정한 `CEF_ARCHIVE`는 공식 아카이브이거나, `scripts/mac-target.sh`에 SHA-256을 적어 둔 [engine](engine/README.md)의 아카이브여야 합니다. 새 작업 폴더에서 CEF 본체와 라이브러리 세 개를 검사하고 보조 앱 다섯 개를 만듭니다. 기존 CEF 캐시는 사용하지 않으며 대상 앱에 이미 CEF나 보조 앱이 들어 있으면 중단합니다. 앱의 실행은 대상 Mac에서 확인하세요.

버전을 바꿀 때 `scripts/mac-target.sh`의 두 아카이브 이름과 SHA-256도 갱신합니다. `sh tests/mac-target.sh`는 인터넷 연결 없이 잘못된 대상과 입력 파일 거부 동작을 검사합니다.

## 사용 예

크로미엄은 폼보다 먼저 시작하고, 폼이 모두 사라진 다음에 끝내야 합니다. [CefStart.pas](examples/browser/CefStart.pas)가 그 일을 하니 프로젝트에 복사해서 씁니다.

```pascal
program Browser;

uses
  Vcl.Forms, CefStart, MainUnit {MainForm};

begin
  if StartCef then
  begin
    Application.Initialize;
    Application.CreateForm(TMainForm, MainForm);
    Application.Run;
  end;
  StopCef;
end.
```

폼에는 **Chromium** 쪽의 `TBrowserWindow`를 놓습니다. 크로미엄이 다 닫힌 다음에 폼을 닫습니다.

```pascal
procedure TMainForm.FormCreate(Sender: TObject);
begin
  Web.LoadURL('https://www.freepascal.org/');
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := Web.IsClosed;
  if not CanClose then
    Web.CloseBrowser(True);
end;

procedure TMainForm.WebBrowserClosed(Sender: TObject);
begin
  Close;
end;
```

`Web.Chromium`에 원본의 `TChromium`이 있어 이벤트와 `ExecuteJavaScript` 등을 모두 쓸 수 있습니다. 주소 칸과 단추까지 있는 예제가 [examples/browser](examples/browser)에 있습니다. 아띠 스튜디오의 소스가 있으면 이렇게 한 번에 빌드합니다.

```sh
ARTI_STUDIO=~/arti-studio scripts/build.sh examples/browser/Browser.dpr
```

### 탭별 로그인 분리

`TBrowserWindow.RequestContext`의 기본값은 `nil`입니다. 이때는 공용 저장소를 사용합니다. 작업마다 쿠키와 사이트 저장소를 분리하려면 CEF 초기화가 끝난 뒤 `uCEFRequestContext`에서 새 컨텍스트를 만들어 `Parent`보다 먼저 지정합니다. 초기화 시점은 `GlobalCEFApp.AddContextInitializedHandler`로 받을 수 있습니다.

```pascal
Context := TCefRequestContextRef.New('', '', '', False, False);
if Context = nil then
  raise Exception.Create('작업용 저장소를 만들 수 없습니다');
Web := TBrowserWindow.Create(Self);
Web.RequestContext := Context;
Web.Parent := Self;
```

첫 인수를 비우면 이 컨텍스트의 사이트 데이터는 메모리에 보관됩니다. 같은 작업의 여러 탭은 같은 `ICefRequestContext`를 지정해 로그인 상태를 공유할 수 있습니다. 생성 중이거나 열린 탭의 컨텍스트는 바꿀 수 없습니다. 작업을 끝낼 때 탭을 닫고 작업에 보관한 컨텍스트 참조도 해제하세요. 생성이 시작되기 전에는 `IsClosed`가 참이며 `CloseBrowser(True)`로 예약을 취소해도 `OnBrowserClosed`가 발생하지 않습니다.

### 어느 컴포넌트를 쓸까

| 컴포넌트 | 쓰는 곳 |
| --- | --- |
| `TBrowserWindow` | 대부분의 경우. 놓기만 하면 브라우저를 만들고 닫습니다. |
| `TOsrBrowserWindow` | 페이지 위에 다른 컨트롤을 겹치거나 그림으로 받을 때. `StartCef(True)`로 시작합니다. |
| `TChromium`과 `TCEFLinkedWindowParent` | 브라우저를 만들고 닫는 때를 직접 정할 때 |

### 알아 둘 것

- 크로미엄의 이벤트 안에서 `ShowModal`이나 메시지 창을 바로 열지 마세요. 그 창이 닫힐 때까지 모든 페이지가 멈춥니다. `uCEFArtiVcl`의 `Application.QueueAsyncCall`로 이벤트가 끝난 뒤에 엽니다. macOS에서는 페이지에 키보드가 있을 때 누른 메뉴 단축키도 크로미엄의 이벤트 안에서 실행되니, 그 메뉴가 여는 창도 같은 방법으로 엽니다.
- 실행 중인 프로그램이 쓰는 폴더(`RootCache`)는 다른 프로그램과 함께 쓸 수 없습니다. `CefStart.pas`는 프로그램마다 다른 폴더를 씁니다.
- 자기만의 스킴이나 렌더러 쪽 이벤트를 쓰려면 보조 프로그램에도 같은 설정이 있어야 합니다. `helper/CefHelper.dpr`을 복사해 고치고, `CEF_HELPER`에 그 실행 파일을 적어 `scripts/cef.sh`를 실행합니다.
- 리눅스에서는 X11이 필요합니다. 웨이랜드에서는 XWayland로 동작합니다.
- 리눅스의 `CefStart.pas`는 크로미엄의 샌드박스를 켜지 않습니다. 믿을 수 없는 페이지를 열 프로그램이라면 [CEF 문서](https://bitbucket.org/chromiumembedded/cef/wiki/GeneralUsage.md)를 보고 켜세요.
- macOS의 `CefStart.pas`는 키체인 암호를 묻지 않도록 쿠키를 암호화하지 않습니다(`UseMockKeyChain`).

## 원본과 다른 점

- 파일 이름을 소문자로 바꿨습니다.
- 핸들, 비동기 호출, 마우스 커서처럼 아띠 스튜디오의 VCL에 없는 것은 새 유닛 `uCEFArti`, `uCEFArtiVcl`, `uCEFArtiX11`이 채웁니다. 원본의 유닛은 이것들을 쓰도록 고쳤습니다.
- `TBufferPanel`과 `TOsrBrowserWindow`: 한글 같은 조합 입력을 macOS와 리눅스에서도 받고, 레티나 화면에서 선명하게 그립니다.
- 리눅스: GTK와 크로미엄이 키보드와 이벤트를 나눠 쓰게 했습니다. 페이지와 다른 칸 사이를 오가도 글자가 맞는 곳에 들어갑니다. 보조 프로그램이 따로 필요합니다.
- macOS: 크로미엄이 응용 프로그램 객체에 바라는 것은 클래스를 바꾸지 않고 메서드를 더해서 맞춥니다.
- 크로미엄의 스레드가 파스칼 코드에 들어와도 0으로 나누기 같은 실수 예외가 켜지지 않게 했습니다. 켜져 있으면 투명한 파비콘을 저장할 때 프로그램이 종료됩니다. `GlobalCEFApp`을 만든 뒤에 시작하는 파스칼 스레드에도 적용됩니다.
- `TCEFWorkScheduler`: 크로미엄이 바쁠 때 쉬지 않고 이어서 일하게 했습니다. 크로미엄은 한 번에 10ms만 일하고 돌아오며, 일이 남았다고 알리지 않습니다. 원본은 그때마다 33ms를 쉬어서 페이지를 여는 일이 그만큼 늦어집니다.
- `TCEFOAuth2Helper`: SHA-256을 Free Pascal에 들어 있는 유닛으로 계산합니다. 원본은 DCPcrypt가 필요합니다.
- `design/cefartireg.pas`: 원본의 유닛마다 있던 `Register` 대신, 아띠 스튜디오의 팔레트에 컴포넌트를 등록합니다.

원본 유닛에서 바꾼 것은 모두 `scripts/arti.patch`에 있습니다. 다음은 뺐습니다.

- FireMonkey용 유닛(`uCEFFMX...`)
- 윈도우의 끌어다 놓기와 입력기, Lazarus의 위젯 세트에서만 쓰는 유닛

## 버전

버전은 CEF의 버전을 따릅니다. 원본의 새 버전을 가져올 때는 이렇게 하고, `scripts/cef.sh`의 `VERSION`도 `src/uCEFVersion.inc`에 맞춥니다.

```sh
scripts/update.sh <CEF4Delphi의 커밋이나 태그>
git diff
tests/run.sh
tests/run-browser.sh
```

`src`의 원본 유닛을 고친 뒤에는 `scripts/update.sh --patch <커밋>`으로 패치를 다시 만듭니다.

## 시험

Free Pascal 3.2.4와 아띠 스튜디오의 소스가 필요합니다. `ARTI_STUDIO`에 소스 폴더를 적습니다.

```sh
tests/run.sh           # 모든 유닛의 컴파일, 팔레트 등록, 화면이 필요 없는 시험
tests/run-browser.sh   # 크로미엄으로 페이지를 열고, 누르고, 쓰고, 닫는 시험
```

## 라이선스

원본과 같습니다. 원본의 조건 전문은 [LICENSE.md](LICENSE.md)에 있습니다. 이 저장소에서 더한 파일도 같은 라이선스입니다.

CEF4Delphi의 저작권은 Salvador Diaz Fau에게 있고, 그 바탕인 DCEF3와 fpCEF3의 저작권은 각 저자에게 있습니다. CEF와 크로미엄에는 각각의 라이선스가 있으며 `scripts/cef.sh`가 프로그램에 함께 넣습니다.

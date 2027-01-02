{ Tests with Chromium itself. They need a screen, and what scripts/cef.sh puts next to the program.
  tests/run-browser.sh does all of that. The page to show is the only parameter. }
program BrowserTests;

uses
  SysUtils, Classes, Vcl.Controls, Vcl.Graphics, Vcl.Forms, Vcl.ExtCtrls, uCEFTypes,
  uCEFInterfaces, uCEFApplication, uCEFBrowserWindow, uCEFOSRBrowserWindow, uCEFChromiumWindow,
  uCEFRequestContext, uCEFDictionaryValue, uCEFArtiVcl, {$IFDEF LINUX}uCEFArti, uCEFArtiX11, {$ENDIF}CefStart;

const
  { How long to wait for each step, in milliseconds }
  Patience = 20000;
  Tick = 50;

type
  TSteps = (stLoad, stScript, stPaint, stClick, stText, stBack, stResize, stHide, stShow,
    {$IFDEF LINUX}stPageKeys, stFormKeys, {$ENDIF}    stOther, stOtherClose, {$IFDEF DARWIN}stPopup, stPopupClose, {$ENDIF}stClose);

  TOsrAccess = class(TOsrBrowserWindow);

  TTestForm = class(TForm)
  private
    FWeb, FPopup: TBrowserWindow;
    FOsr: TOsrBrowserWindow;
    FOther: TChromiumWindow;
    FTimer: TTimer;
    FStep: TSteps;
    FWaited: Integer;
    FWebTitle, FOsrTitle, FOtherTitle, FWebLog, FOsrLog: string;
    FOtherCreated, FOtherClosed: Boolean;
    procedure PrepareWeb(Sender: TObject);
    procedure CheckContext;
    procedure WebTitle(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
    procedure OsrTitle(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
    procedure OtherTitle(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
    procedure WebMessage(Sender: TObject; const Browser: ICefBrowser; Level: TCefLogSeverity;
      const Message, Source: ustring; Line: Integer; out Result: Boolean);
    procedure OsrMessage(Sender: TObject; const Browser: ICefBrowser; Level: TCefLogSeverity;
      const Message, Source: ustring; Line: Integer; out Result: Boolean);
    { The page opens a popup, which comes into FPopup. }
    procedure WebPopup(Sender: TObject; const Browser: ICefBrowser; const Frame: ICefFrame;
      PopupID: Integer; const TargetURL, TargetName: ustring; Disposition: TCefWindowOpenDisposition;
      Gesture: Boolean; const Features: TCefPopupFeatures; var WindowInfo: TCefWindowInfo;
      var Client: ICefClient; var Settings: TCefBrowserSettings; var Extra: ICefDictionaryValue;
      var NoJS: Boolean; var Result: Boolean);
    procedure OtherCreated(Sender: TObject);
    procedure OtherClosed(Sender: TObject);
    procedure Closed(Sender: TObject);
    procedure MayClose(Sender: TObject; var CanClose: Boolean);
    procedure Look(Sender: TObject);
    function Done: Boolean;
    procedure Next;
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  Form: TTestForm;
  Page: ustring;
  Failed: Integer;
  Finished: Boolean;

{ WriteLn has no place to write to in a program for macOS that was opened as one. This always has. }
procedure Say(const Text: string);
var
  Line: string;
begin
  Line := Text + LineEnding;
  FileWrite(StdOutputHandle, Line[1], Length(Line));
end;

procedure Check(const Name: string; Good: Boolean);
begin
  if Good then
    Say('ok   ' + Name)
  else
  begin
    Say('FAIL ' + Name);
    Inc(Failed);
  end;
end;

constructor TTestForm.Create(AOwner: TComponent);
begin
  CreateNew(AOwner);
  Caption := 'BrowserTests';
  SetBounds(100, 100, 700, 400);
  OnCloseQuery := MayClose;
  FWeb := TBrowserWindow.Create(Self);
  GlobalCEFApp.AddContextInitializedHandler(PrepareWeb);
  FWeb.SetBounds(0, 0, 300, 300);
  FWeb.Chromium.OnTitleChange := WebTitle;
  FWeb.Chromium.OnConsoleMessage := WebMessage;
  FWeb.OnBrowserClosed := Closed;
  FWeb.LoadURL(Page);
  FOsr := TOsrBrowserWindow.Create(Self);
  FOsr.Parent := Self;
  FOsr.SetBounds(320, 0, 300, 300);
  FOsr.Chromium.OnTitleChange := OsrTitle;
  FOsr.Chromium.OnConsoleMessage := OsrMessage;
  FOsr.OnBrowserClosed := Closed;
  FOsr.LoadURL(Page);
{$IFDEF DARWIN}
  Check('the form has its view', Handle <> 0);
  Check('a control has its own view', (FOsr.Handle <> 0) and (FOsr.Handle <> Handle));
{$ENDIF}
  FTimer := TTimer.Create(Self);
  FTimer.Interval := Tick;
  FTimer.OnTimer := Look;
end;

procedure TTestForm.PrepareWeb(Sender: TObject);
begin
  GlobalCEFApp.RemoveContextInitializedHandler(PrepareWeb);
  FWeb.RequestContext := TCefRequestContextRef.New('', '', '', False, False);
  Check('in-memory context created', FWeb.RequestContext <> nil);
  if FWeb.RequestContext <> nil then
    FWeb.Parent := Self;
end;

procedure TTestForm.CheckContext;
var
  Actual: ICefRequestContext;
  Rejected: Boolean;
begin
  Actual := FWeb.Chromium.RequestContext;
  Check('uses the requested storage', (Actual <> nil) and (FWeb.RequestContext <> nil)
    and Actual.IsSharingWith(FWeb.RequestContext));
  Check('separate from global storage', (Actual <> nil)
    and not Actual.IsSharingWith(TCefRequestContextRef.Global));
  Rejected := False;
  try
    FWeb.RequestContext := nil;
  except
    on EInvalidOperation do Rejected := True;
  end;
  Check('cannot replace a live context', Rejected and (FWeb.RequestContext <> nil));
end;

procedure TTestForm.WebTitle(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
begin
  FWebTitle := UTF8Encode(Title);
end;

procedure TTestForm.OsrTitle(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
begin
  FOsrTitle := UTF8Encode(Title);
end;

procedure TTestForm.OtherTitle(Sender: TObject; const Browser: ICefBrowser;
  const Title: ustring);
begin
  FOtherTitle := UTF8Encode(Title);
end;

procedure TTestForm.WebMessage(Sender: TObject; const Browser: ICefBrowser;
  Level: TCefLogSeverity; const Message, Source: ustring; Line: Integer; out Result: Boolean);
begin
  FWebLog := UTF8Encode(Message);
  Result := True;
end;

procedure TTestForm.OsrMessage(Sender: TObject; const Browser: ICefBrowser;
  Level: TCefLogSeverity; const Message, Source: ustring; Line: Integer; out Result: Boolean);
begin
  FOsrLog := UTF8Encode(Message);
  Result := True;
end;

procedure TTestForm.WebPopup(Sender: TObject; const Browser: ICefBrowser; const Frame: ICefFrame;
  PopupID: Integer; const TargetURL, TargetName: ustring; Disposition: TCefWindowOpenDisposition;
  Gesture: Boolean; const Features: TCefPopupFeatures; var WindowInfo: TCefWindowInfo;
  var Client: ICefClient; var Settings: TCefBrowserSettings; var Extra: ICefDictionaryValue;
  var NoJS: Boolean; var Result: Boolean);
begin
  FPopup := TBrowserWindow.Create(Self);
  FPopup.SetBounds(320, 310, 300, 80);
  FPopup.Parent := Self;
  Result := not FPopup.TakePopup(WindowInfo, Client);
end;

procedure TTestForm.OtherCreated(Sender: TObject);
begin
  FOtherCreated := True;
  FOther.LoadURL(Page);
end;

procedure TTestForm.OtherClosed(Sender: TObject);
begin
  FOtherClosed := True;
end;

procedure TTestForm.Closed(Sender: TObject);
begin
  Close;
end;

procedure TTestForm.MayClose(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := FWeb.IsClosed and FOsr.IsClosed;
  if CanClose then
    Finished := True
  else
  begin
    FWeb.CloseBrowser(True);
    FOsr.CloseBrowser(True);
  end;
end;

{ Whether the step that is under way has come to its end }
{$IFDEF LINUX}
function KeysWindow: TXWindow;
var
  Revert: LongInt;
begin
  Result := 0;
  if HasX11 then
    X11.GetInputFocus(CefDefaultXDisplay, Result, Revert);
end;

function WindowAbove(Window: TXWindow): TXWindow;
var
  Root: TXWindow;
  Children: Pointer;
  Count: LongWord;
begin
  Children := nil;
  Result := 0;
  X11.QueryTree(CefDefaultXDisplay, Window, Root, Result, Children, Count);
  if Children <> nil then
    X11.Free(Children);
end;

{ With the window of the form itself the keys would go to the page, if the pointer is over that. So
  they have to be in the small window inside of it that GTK has for them. }
function GtkHasKeys(Page: TXWindow): Boolean;
var
  Keys, Above: TXWindow;
begin
  Result := False;
  Keys := KeysWindow;
  if Keys <= 1 then
    Exit;
  Above := WindowAbove(Keys);
  while (Page <> 0) and (Page <> Keys) do
  begin
    Result := Result or (Page = Above);
    Page := WindowAbove(Page);
  end;
  Result := Result and (Page = 0) and (WindowAbove(Above) <> 0);
end;
{$ENDIF}

function TTestForm.Done: Boolean;
var
  Pixel: PCardinal;
begin
  Result := False;
  case FStep of
    stLoad: Result := (FWebTitle = 'ready') and (FOsrTitle = 'ready');
    stScript: Result := FWebLog = 'sum 42';
    stPaint:
      if FOsr.BeginBufferDraw then
      try
        Pixel := FOsr.BufferBits;
        Result := (Pixel <> nil) and (Pixel^ and $FFFFFF = $3366CC) and
          (FOsr.BufferWidth = Round(FOsr.Width * FOsr.BufferScale));
      finally
        FOsr.EndBufferDraw;
      end;
    stClick: Result := FOsrTitle = 'clicked';
    stText: Result := FOsrTitle = 'text 한글';
    stBack: Result := FOsrTitle = 'text 한';
    stResize: Result := (FWebLog = 'width 280') and (FOsrLog = 'width 250');
    stHide: Result := FWaited > 300;
    stShow: Result := FWebLog = 'visible 280';
    {$IFDEF LINUX}
    stPageKeys: Result := KeysWindow = FWeb.Chromium.WindowHandle;
    stFormKeys: Result := GtkHasKeys(FWeb.Handle);
    {$ENDIF}
    stOther: Result := FOtherCreated and (FOtherTitle = 'ready');
    stOtherClose: Result := FOtherClosed;
    {$IFDEF DARWIN}
    stPopup: Result := FWebLog = 'popup answer';
    stPopupClose: Result := (FPopup <> nil) and FPopup.IsClosed;
    {$ENDIF}
    stClose: ;
  end;
end;

const
  StepNames: array[TSteps] of string = ('pages load', 'script', 'off-screen page has its color',
    'click', 'Korean text', 'Backspace', 'new size', 'hidden', 'visible again',
    {$IFDEF LINUX}'the page has the keys', 'GTK has the keys back', {$ENDIF}    'TChromiumWindow', 'TChromiumWindow closes',
    {$IFDEF DARWIN}'popup talks to its opener', 'popup closes itself', {$ENDIF}'everything closes');

procedure TTestForm.Next;

  procedure Click(X, Y: Integer);
  begin
    TOsrAccess(FOsr).MouseMove([], X, Y);
    TOsrAccess(FOsr).MouseDown(mbLeft, [ssLeft], X, Y);
    TOsrAccess(FOsr).MouseUp(mbLeft, [], X, Y);
  end;

var
  Key: Word;
  {$IFDEF DARWIN}
  Values: ICefDictionaryValue;
  {$ENDIF}
begin
  Inc(FStep);
  FWaited := 0;
  case FStep of
    stScript:
      begin
        CheckContext;
        FWeb.Chromium.ExecuteJavaScript('console.log("sum " + (20 + 22))', 'about:blank');
      end;
    stClick: Click(60, 40);
    stText:
      begin
        FOsr.SetFocus;
        Click(60, 95);
        TOsrAccess(FOsr).TextInput('한글');
      end;
    stBack:
      begin
        Key := VK_BACK;
        TOsrAccess(FOsr).KeyDown(Key, []);
        Key := VK_BACK;
        TOsrAccess(FOsr).KeyUp(Key, []);
      end;
    stResize:
      begin
        FWeb.Width := 280;
        FOsr.Width := 250;
      end;
    stHide: FWeb.Visible := False;
    stShow:
      begin
        FWeb.Visible := True;
        FWeb.Chromium.ExecuteJavaScript('console.log("visible " + innerWidth)', 'about:blank');
      end;
    {$IFDEF LINUX}
    stPageKeys:
      begin
        FWeb.SetFocus;
        { What the X server does when the user clicks in the page }
        CefGiveKeys(FWeb.Chromium.WindowHandle);
      end;
    stFormKeys: FOsr.SetFocus;
    {$ENDIF}
    stOther:
      begin
        FOther := TChromiumWindow.Create(Self);
        FOther.Parent := Self;
        FOther.SetBounds(0, 310, 300, 80);
        FOther.ChromiumBrowser.OnTitleChange := OtherTitle;
        FOther.OnAfterCreated := OtherCreated;
        FOther.OnBeforeClose := OtherClosed;
        Check('TChromiumWindow makes a browser', FOther.CreateBrowser);
      end;
    stOtherClose: FOther.CloseBrowser(True);
    {$IFDEF DARWIN}
    stPopup:
      begin
        FWeb.Chromium.OnBeforePopup := WebPopup;
        { Chromium blocks a popup that no user has asked for. }
        Values := TCefDictionaryValueRef.New;
        Values.SetBool('userGesture', True);
        Values.SetString('expression', 'onmessage = event => console.log("popup " + event.data); ' +
          'popup = open("about:blank", "popup", "width=300"); ' +
          'popup.eval("opener.postMessage(''answer'', ''*'')")');
        FWeb.Chromium.ExecuteDevToolsMethod(0, 'Runtime.evaluate', Values);
      end;
    stPopupClose: FWeb.Chromium.ExecuteJavaScript('popup.close()', 'about:blank');
    {$ENDIF}
    stClose: Close;
  end;
end;

procedure TTestForm.Look(Sender: TObject);
begin
  Inc(FWaited, Tick);
  if Done then
  begin
    Check(StepNames[FStep], True);
    Next;
  end
  else if FWaited > Patience then
  begin
    Check(StepNames[FStep] + ': "' + FWebTitle + '", "' + FOsrTitle + '", "' + FOtherTitle +
      '", "' + FWebLog + '", "' + FOsrLog + '"', False);
    if FStep = stClose then
      { It hangs. Nothing gentler is left. }
      Halt(1);
    Next;
  end;
end;

begin
  Page := UTF8Decode('file://' + ParamStr(1));
  if StartCef(True, True) then
  begin
    Application.Initialize;
    Application.CreateForm(TTestForm, Form);
    Application.Run;
    FreeAndNil(Form);
  end
  else
    Check('Chromium starts: ' + UTF8Encode(GlobalCEFApp.LastErrorMessage), False);
  StopCef;
  Check(StepNames[stClose], Finished);
  if Failed > 0 then
    Halt(1);
  Say('All tests with Chromium passed');
end.

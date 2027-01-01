{ Tests of what is different in the package for Arti Studio. They need neither a screen nor
  Chromium. }
program CefTests;

{$APPTYPE CONSOLE}

uses
  SysUtils, Classes, Math, {$ifdef UNIX}ctypes, UnixType, pthreads, {$endif}Vcl.Controls, Vcl.Graphics, Vcl.Forms, uCEFTypes, uCEFArti, uCEFArtiVcl,
  uCEFBrowserBitmap, uCEFBufferPanel, uCEFOAuth2Helper, uCEFChromium, uCEFLinkedWindowParent,
  uCEFMiscFunctions, uCEFWorkScheduler, uCEFApplicationCore, uCEFApplication, uCEFBrowserWindow, uCEFRequestContext, uCEFInterfaces, uCEFBrowser;

type
  TListener = class
    Heard: string;
    Text: UnicodeString;
    Canceled: Integer;
    procedure First(Data: PtrInt);
    procedure Second(Data: PtrInt);
    procedure Notify(Sender: TObject);
    procedure Commit(Sender: TObject; const AText: ustring; const Range: PCefRange;
      Position: Integer);
    procedure Compose(Sender: TObject; const AText: ustring;
      const Underlines: TCefCompositionUnderlineDynArray; const Range, Selection: TCefRange);
    procedure Cancel(Sender: TObject);
  end;

  { Queues a call in a thread that is not the main one }
  TOther = class(TThread)
    Listener: TListener;
    procedure Execute; override;
  end;

  { In place of CEF. The first calls take up all the time that CEF gives itself. }
  TBusyScheduler = class(TCEFWorkScheduler)
  protected
    procedure DoMessageLoopWork; override;
  public
    Busy, Calls: Integer;
    Ended: QWord;
    Pauses: array[1..40] of Integer;
  end;

  TPanelAccess = class(TBufferPanel);
  THelperAccess = class(TCEFOAuth2Helper);

var
  Failed: Integer;

procedure Check(const Name: string; Good: Boolean);
begin
  if Good then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failed);
  end;
end;

procedure TListener.First(Data: PtrInt);
begin
  Heard := Heard + Format('1:%d ', [Data]);
end;

procedure TListener.Second(Data: PtrInt);
begin
  Heard := Heard + Format('2:%d ', [Data]);
  Application.QueueAsyncCall(First, Data + 1);
end;

procedure TListener.Notify(Sender: TObject);
begin
  Heard := Heard + 'n ';
end;

procedure TListener.Commit(Sender: TObject; const AText: ustring; const Range: PCefRange;
  Position: Integer);
begin
  Text := Text + AText;
end;

procedure TListener.Compose(Sender: TObject; const AText: ustring;
  const Underlines: TCefCompositionUnderlineDynArray; const Range, Selection: TCefRange);
begin
  Text := Text + '[' + AText + ']';
  Check('underline', (Length(Underlines) = 1) and
    (Integer(Underlines[0].range.to_) = Length(AText)));
end;

procedure TListener.Cancel(Sender: TObject);
begin
  Inc(Canceled);
end;

procedure TOther.Execute;
begin
  Application.QueueAsyncCall(Listener.First, 7);
end;

procedure TestCalls;
var
  Listener, Gone: TListener;
  Other: TOther;
begin
  Listener := TListener.Create;
  Gone := TListener.Create;
  try
    Application.QueueAsyncCall(Listener.First, 1);
    Application.QueueAsyncCall(Gone.First, 2);
    Application.QueueAsyncCall(Listener.Second, 3);
    Check('calls wait', Listener.Heard = '');
    Application.RemoveAsyncCalls(Gone);
    while CheckSynchronize do ;
    Check('calls come in turn: ' + Listener.Heard, Listener.Heard = '1:1 2:3 1:4 ');
    Check('forgotten calls do not come', Gone.Heard = '');
    Listener.Heard := '';
    Other := TOther.Create(True);
    Other.Listener := Listener;
    Other.Start;
    Other.WaitFor;
    Other.Free;
    while CheckSynchronize do ;
    Check('a call from another thread', Listener.Heard = '1:7 ');
  finally
    Gone.Free;
    Listener.Free;
  end;
end;

procedure TBusyScheduler.DoMessageLoopWork;
begin
  if (Calls > 0) and (Calls <= High(Pauses)) then
    Pauses[Calls] := GetTickCount64 - Ended;
  Inc(Calls);
  if Calls <= Busy then
    Sleep(11);
  Ended := GetTickCount64;
end;

{ CEF does not say that it has more to do than fits into one call. }
procedure TestWorkLeft;
var
  Scheduler: TBusyScheduler;

  procedure Run(Busy, Calls: Integer);
  var
    Start: QWord;
  begin
    Scheduler.Calls := 0;
    Scheduler.Busy := Busy;
    Start := GetTickCount64;
    Scheduler.ScheduleMessagePumpWork(0);
    while (Scheduler.Calls < Calls) and (GetTickCount64 - Start < 20000) do
      CheckSynchronize(1);
  end;

  { A busy computer lengthens some of them. }
  function Short(First, Last: Integer): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := First to Last do
      if Scheduler.Pauses[I] < 25 then
        Inc(Result);
  end;

begin
  Scheduler := TBusyScheduler.Create(nil);
  try
    Run(10, 13);
    Check(Format('the rest of the work goes on at once: %d of 10', [Short(1, 10)]), Short(1, 10) > 5);
    Check('then the calls are far apart again', Short(11, 12) = 0);
    Run(40, 36);
    Check(Format('also when there is a lot: %d of 30', [Short(1, 30)]), Short(1, 30) > 15);
    Check('but not without end', Short(31, 35) = 0);
  finally
    Scheduler.Free;
  end;
end;

procedure TestMethodList;
var
  List: TCefMethodList;
  Listener: TListener;
  Event: TNotifyEvent;
begin
  List := TCefMethodList.Create;
  Listener := TListener.Create;
  try
    Event := Listener.Notify;
    List.Add(TMethod(Event));
    List.Add(TMethod(Event));
    List.CallNotifyEvents(nil);
    Check('one call for one listener', Listener.Heard = 'n ');
    List.Remove(TMethod(Event));
    List.CallNotifyEvents(nil);
    Check('none after it has gone', Listener.Heard = 'n ');
  finally
    Listener.Free;
    List.Free;
  end;
end;

procedure TestBitmap;
var
  Bitmap: TCEFBrowserBitmap;
begin
  Bitmap := TCEFBrowserBitmap.Create;
  try
    Bitmap.PixelFormat := pf32bit;
    Check('new size', Bitmap.UpdateDimensions(5, 3));
    Check('same size', not Bitmap.UpdateDimensions(5, 3));
    Check('line', Bitmap.ScanlineSize = 20);
    Check('lines follow each other from the top', (Bitmap.BufferBits = Bitmap.ScanLine[0]) and
      (PByte(Bitmap.ScanLine[1]) - PByte(Bitmap.ScanLine[0]) = 20));
  finally
    Bitmap.Free;
  end;
end;

procedure TestPanel;
var
  Form: TForm;
  Panel: TBufferPanel;
  Listener: TListener;
  Pixel: PCardinal;
  R: TRect;
begin
  // The panel asks it for the scale. It is not started, so it loads nothing.
  GlobalCEFApp := TCefApplication.Create;
  Form := TForm.CreateNew(nil);
  Listener := TListener.Create;
  try
    Panel := TBufferPanel.Create(Form);
    Panel.Parent := Form;
    Panel.SetBounds(0, 0, 40, 30);
    Check('buffer', Panel.UpdateBufferDimensions(40, 30) and (Panel.BufferWidth = 40));
    Check('buffer as large as the panel', Panel.BufferIsResized);
    Pixel := Panel.BufferBits;
    Pixel^ := $FF102030;
    Check('order of the colors', Panel.Buffer.Canvas.Pixels[0, 0] = $302010);
    Panel.BufferScale := 2;
    Check('too small for a sharp screen', not Panel.BufferIsResized);
    Panel.UpdateBufferDimensions(80, 60);
    Check('large enough', Panel.BufferIsResized);

    Check('no text', not TPanelAccess(Panel).TextInputRect(R));
    Panel.OnIMECommitText := Listener.Commit;
    Panel.OnIMESetComposition := Listener.Compose;
    Panel.OnIMECancelComposition := Listener.Cancel;
    Check('text', TPanelAccess(Panel).TextInputRect(R));
    TPanelAccess(Panel).TextComposition('하');
    TPanelAccess(Panel).TextComposition('한');
    TPanelAccess(Panel).TextInput('한');
    TPanelAccess(Panel).TextComposition('');
    Check('Korean', Listener.Text = UTF8Decode('[하][한]한'));
    Check('nothing to cancel', Listener.Canceled = 0);
    TPanelAccess(Panel).TextComposition('ㄱ');
    TPanelAccess(Panel).TextComposition('');
    Check('canceled', Listener.Canceled = 1);
  finally
    Form.Free;
    Listener.Free;
    FreeAndNil(GlobalCEFApp);
  end;
end;

{ Without Chromium nothing may happen, and nothing may break. }
procedure TestWithoutChromium;
var
  Form: TForm;
  Browser: TChromium;
  Host: TCEFLinkedWindowParent;
begin
  Form := TForm.CreateNew(nil);
  try
    Browser := TChromium.Create(Form);
    Host := TCEFLinkedWindowParent.Create(Form);
    Host.Parent := Form;
    Host.Chromium := Browser;
    Host.Align := alClient;
    Host.Hint := 'mine';
    Host.ShowHint := True;
    Check('no window without a screen', Host.Handle = 0);
    Check('the hint is still there', Host.Hint = 'mine');
    Check('no browser', not Browser.Initialized);
    Browser.Free;
    Check('the browser is forgotten', Host.Chromium = nil);
  finally
    Form.Free;
  end;
end;

procedure TestWindowContexts;
var
  First, Second: TBrowserWindow;
  Storage: TCefRequestContext;
  Context: ICefRequestContext;
begin
  { Only reference ownership is tested here. BrowserTests checks actual storage. }
  FillChar(Storage, SizeOf(Storage), 0);
  Context := TCefRequestContextRef.Create(@Storage);
  First := TBrowserWindow.Create(nil);
  Second := TBrowserWindow.Create(nil);
  try
    Check('default context', (First.RequestContext = nil) and (Second.RequestContext = nil));
    First.RequestContext := Context;
    Check('context is per window', (First.RequestContext = Context) and (Second.RequestContext = nil));
    Second.RequestContext := Context;
    First.Free;
    First := nil;
    Check('shared reference survives closing a tab', Second.RequestContext = Context);
    Check('cannot start before CEF', not Second.Chromium.CreateBrowser(nil, '', Context));
    Check('failed creation is not pending', Second.IsClosed);
    Second.CloseBrowser(True);
    Second.RequestContext := nil;
    Check('can reset an unopened window', Second.RequestContext = nil);
  finally
    Second.Free;
    First.Free;
  end;
end;

var
  DevToolsBytes: UTF8String;
  DevToolsCalls: Integer;

function CaptureMessage(Self: PCefBrowserHost; const Data: Pointer; Size: NativeUInt): Integer; stdcall;
begin
  Inc(DevToolsCalls);
  SetString(DevToolsBytes, PAnsiChar(Data), Size);
  Result := Ord(DevToolsCalls = 1);
end;

procedure TestDevToolsMessage;
var
  Storage: TCefBrowserHost;
  Host: ICefBrowserHost;
  MessageText: UnicodeString;
const
  Expected: UTF8String = '{"text":"'#$EC#$97#$B0#$ED#$95#$84#$F0#$9F#$8C#$8D'"}';
begin
  FillChar(Storage, SizeOf(Storage), 0);
  Storage.send_dev_tools_message := CaptureMessage;
  Host := TCefBrowserHostRef.UnWrap(@Storage);
  MessageText := '{"text":"'#$C5F0#$D544#$D83C#$DF0D'"}';
  Check('empty DevTools message rejected locally', not Host.SendDevToolsMessage('') and (DevToolsCalls = 0));
  Check('DevTools UTF-8 including non-BMP', Host.SendDevToolsMessage(MessageText) and
    (DevToolsBytes = Expected) and (DevToolsCalls = 1));
  Check('DevTools send failure propagated', not Host.SendDevToolsMessage('{}') and
    (DevToolsBytes = '{}') and (DevToolsCalls = 2));
  Host := nil;
end;

procedure TestHash;
var
  Helper: TCEFOAuth2Helper;
  Hash: TCefCustomByteArray;
  Hex: string;
  B: Byte;
begin
  Helper := TCEFOAuth2Helper.Create;
  try
    Hash := THelperAccess(Helper).CalculateSHA256Hash('abc');
    Hex := '';
    for B in Hash do
      Hex := Hex + LowerCase(IntToHex(B, 2));
    Check('SHA-256',
      Hex = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  finally
    Helper.Free;
  end;
end;

{$ifdef UNIX}
threadvar
  Entered: Integer;

var
  ForeignMask: TFPUExceptionMask;

{ Free Pascal did not make this thread, as with those of Chromium. The first use of a threadvar is
  what makes it known to Free Pascal, and that sets the exceptions of the thread. }
function Foreign(Data: Pointer): Pointer; cdecl;
begin
  Entered := 1;
  ForeignMask := GetExceptionMask;
  Result := nil;
end;

procedure TestForeignThread;
var
  App: TCefApplicationCore;
  Thread: pthread_t;
begin
  App := TCefApplicationCore.Create;
  try
    ForeignMask := [];
    Check('a thread of the system', pthread_create(@Thread, nil, @Foreign, nil) = 0);
    pthread_join(Thread, nil);
    Check('dividing by zero does not stop a thread of Chromium',
      [exInvalidOp, exZeroDivide, exOverflow] <= ForeignMask);
  finally
    App.Free;
  end;
end;
{$endif}

begin
  Application.Initialize;
  TestCalls;
  TestWorkLeft;
  TestMethodList;
  TestBitmap;
  TestPanel;
  TestWithoutChromium;
  TestWindowContexts;
  TestDevToolsMessage;
  TestHash;
  {$ifdef UNIX}
  TestForeignThread;
  {$endif}
  if Failed > 0 then
  begin
    WriteLn(Failed, ' failed');
    Halt(1);
  end;
  WriteLn('All tests passed');
end.

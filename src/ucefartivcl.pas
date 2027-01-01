{ What CEF4Delphi takes from the LCL when it is compiled for Lazarus, made with the VCL of Arti
  Studio: the window handle of a control, calls that wait for the event loop, and the few types
  that go with them.

  This unit is not part of CEF4Delphi. It belongs to its package for Arti Studio, and has the same
  license. See LICENSE.md. }
unit uCEFArtiVcl;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Vcl.Controls, Vcl.Graphics, Vcl.Forms, uCEFTypes;

const
  { The pointers that the VCL of Arti Studio does not have, as the nearest that it has }
  crHelp = crDefault;
  crHSplit = crSizeWE;
  crVSplit = crSizeNS;
  crSizeAll = crDefault;
  crAppStart = crHourGlass;
  crNo = crDefault;
  crDrag = crDefault;

type
  TUTF8Char = string;

  { A pixel as CEF paints it }
  TRGBQuad = record
    rgbBlue, rgbGreen, rgbRed, rgbReserved: Byte;
  end;

  { Those who want to hear of something }
  TCefMethodList = class
  private
    FItems: array of TMethod;
    function IndexOf(const Method: TMethod): Integer;
  public
    procedure Add(const Method: TMethod);
    procedure Remove(const Method: TMethod);
    { All of them have to be a TNotifyEvent. }
    procedure CallNotifyEvents(Sender: TObject);
  end;

  TCefAsyncMethod = procedure(Data: PtrInt) of object;

  { The LCL gives every control a Handle. The VCL of Arti Studio has none, so this looks for it. }
  TCefWinControlHelper = class helper for TWinControl
  private
    function GetHandle: TCefWindowHandle;
  public
    { The NSView on macOS, the X11 window on Linux. Zero when there is none. Makes the control if
      need be. }
    property Handle: TCefWindowHandle read GetHandle;
  end;

  TCefApplicationHelper = class helper for TApplication
  public
    { Calls Method in the main thread, after the event that is under way. Any thread may ask. }
    procedure QueueAsyncCall(const Method: TCefAsyncMethod; Data: PtrInt);
    { Forgets the calls to the methods of this object }
    procedure RemoveAsyncCalls(const AnObject: TObject);
  end;

  TCefScreenHelper = class helper for TScreen
  private
    function GetZero: Integer;
    function GetDesktopHeight: Integer;
    function GetDesktopWidth: Integer;
  public
    property DesktopLeft: Integer read GetZero;
    property DesktopTop: Integer read GetZero;
    property DesktopHeight: Integer read GetDesktopHeight;
    property DesktopWidth: Integer read GetDesktopWidth;
  end;

implementation

uses
  SyncObjs, uCEFArti;

{ TCefMethodList }

function TCefMethodList.IndexOf(const Method: TMethod): Integer;
begin
  Result := High(FItems);
  while (Result >= 0) and ((FItems[Result].Code <> Method.Code) or
    (FItems[Result].Data <> Method.Data)) do
    Dec(Result);
end;

procedure TCefMethodList.Add(const Method: TMethod);
begin
  if IndexOf(Method) < 0 then
    Insert(Method, FItems, Length(FItems));
end;

procedure TCefMethodList.Remove(const Method: TMethod);
var
  I: Integer;
begin
  I := IndexOf(Method);
  if I >= 0 then
    Delete(FItems, I, 1);
end;

procedure TCefMethodList.CallNotifyEvents(Sender: TObject);
var
  All: array of TMethod;
  Method: TMethod;
begin
  All := Copy(FItems);
  for Method in All do
    { One of them may take away another. }
    if IndexOf(Method) >= 0 then
      TNotifyEvent(Method)(Sender);
end;

{ Calls that wait }

type
  TAsyncCall = class
    Method: TCefAsyncMethod;
    Data: PtrInt;
    procedure Run;
  end;

var
  CallLock: TCriticalSection;
  Calls: TFPList;

procedure TAsyncCall.Run;
var
  Wanted: Boolean;
  ToCall: TCefAsyncMethod;
  Value: PtrInt;
begin
  CallLock.Acquire;
  try
    Calls.Remove(Self);
    ToCall := Method;
    Value := Data;
    Wanted := Assigned(ToCall);
  finally
    CallLock.Release;
  end;
  Free;
  if Wanted then
    ToCall(Value);
end;

procedure TCefApplicationHelper.QueueAsyncCall(const Method: TCefAsyncMethod; Data: PtrInt);
var
  Call: TAsyncCall;
begin
  { The threads of CEF are not those of TThread. As long as the program has none of those, ForceQueue
    would call at once. }
  IsMultiThread := True;
  Call := TAsyncCall.Create;
  Call.Method := Method;
  Call.Data := Data;
  CallLock.Acquire;
  try
    Calls.Add(Call);
  finally
    CallLock.Release;
  end;
  TThread.ForceQueue(nil, @Call.Run);
end;

procedure TCefApplicationHelper.RemoveAsyncCalls(const AnObject: TObject);
var
  I: Integer;
begin
  CallLock.Acquire;
  try
    for I := 0 to Calls.Count - 1 do
      if TMethod(TAsyncCall(Calls[I]).Method).Data = Pointer(AnObject) then
        TAsyncCall(Calls[I]).Method := nil;
  finally
    CallLock.Release;
  end;
end;

{ The screen }

function TCefScreenHelper.GetZero: Integer;
begin
  Result := 0;
end;

function TCefScreenHelper.GetDesktopHeight: Integer;
begin
  Result := Height;
end;

function TCefScreenHelper.GetDesktopWidth: Integer;
begin
  Result := Width;
end;

{ The window of a control. The backends of the VCL keep it to themselves. On macOS its views can be
  asked for their control. Elsewhere the hint of a control is handed on to the system, where it can
  be read again. So the control gets a hint that nothing else has, for as long as it takes to look
  for it. The VCL of Arti Studio 0.5 shows the hints on macOS itself and no longer hands them on. }

type
  TControlAccess = class(TWinControl);

var
  LastMark: Integer = 0;

function TCefWinControlHelper.GetHandle: TCefWindowHandle;
var
  Mark: string;
{$ifdef DARWIN}
  Known: Boolean;
{$endif}
begin
  Result := 0;
  HandleNeeded;
  if Widget = nil then
    Exit;
{$ifdef DARWIN}
  Result := CefViewOfWidget(Pointer(Widget), Known);
  if Known then
    Exit;
{$endif}
  Inc(LastMark);
  Mark := Format('uCEFArti %d %d', [GetProcessID, LastMark]);
  Widget.SetHint(Mark);
  try
    Result := CefWindowWithHint(Mark);
  finally
    { Back to the hint of the control }
    TControlAccess(Self).HintChanged;
  end;
end;

initialization
  CallLock := TCriticalSection.Create;
  Calls := TFPList.Create;

{ Not freed: a thread of CEF may still ask while the program ends. }
end.

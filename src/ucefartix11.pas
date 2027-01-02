{ The few functions of the X server that CEF4Delphi needs on Linux. The units xlib and x of Free
  Pascal would link the program with libX11, and then it could neither be made for Linux on a Mac
  nor run where there is no X server. So the library is loaded when it is needed first.

  This unit is not part of CEF4Delphi. It belongs to its package for Arti Studio, and has the same
  license. See LICENSE.md. }
unit uCEFArtiX11;

{$mode objfpc}{$H+}

interface

{$ifdef LINUX}
type
  PXDisplay = type Pointer;
  { XID and Atom are an unsigned long, which is as long as a pointer. }
  TXWindow = PtrUInt;
  TXAtom = PtrUInt;
  TAtom = TXAtom;

  PXWindowChanges = ^TXWindowChanges;
  TXWindowChanges = record
    x, y, width, height, border_width: LongInt;
    sibling: TXWindow;
    stack_mode: LongInt;
  end;

  TXEvent = record
    case Integer of
      0: (_type: LongInt);
      1: (pad: array[0..23] of PtrInt);
  end;

const
  CWX = 1 shl 0;
  CWY = 1 shl 1;
  CWWidth = 1 shl 2;
  CWHeight = 1 shl 3;
  XA_ATOM = 4;
  PropModeReplace = 0;
  RevertToNone = 0;
  RevertToParent = 2;
  XNone = 0;
  CurrentTime = 0;

  KeyPressMask = 1 shl 0;
  ExposureMask = 1 shl 15;
  KeyPress = 2;
  Expose = 12;
  ClientMessage = 33;

type
  { Xlib without its first letter }
  TX11 = record
    OpenDisplay: function(Name: PAnsiChar): PXDisplay; cdecl;
    CloseDisplay: function(Display: PXDisplay): LongInt; cdecl;
    DefaultScreen: function(Display: PXDisplay): LongInt; cdecl;
    DefaultVisual: function(Display: PXDisplay; Screen: LongInt): Pointer; cdecl;
    VisualIDFromVisual: function(Visual: Pointer): PtrUInt; cdecl;
    RootWindow: function(Display: PXDisplay; Screen: LongInt): TXWindow; cdecl;
    BlackPixel: function(Display: PXDisplay; Screen: LongInt): PtrUInt; cdecl;
    WhitePixel: function(Display: PXDisplay; Screen: LongInt): PtrUInt; cdecl;
    DefaultGC: function(Display: PXDisplay; Screen: LongInt): Pointer; cdecl;
    CreateSimpleWindow: function(Display: PXDisplay; Parent: TXWindow; X, Y: LongInt;
      Width, Height, BorderWidth: LongWord; Border, Background: PtrUInt): TXWindow; cdecl;
    DestroyWindow: function(Display: PXDisplay; Window: TXWindow): LongInt; cdecl;
    MapWindow: function(Display: PXDisplay; Window: TXWindow): LongInt; cdecl;
    StoreName: function(Display: PXDisplay; Window: TXWindow; Name: PAnsiChar): LongInt; cdecl;
    SelectInput: function(Display: PXDisplay; Window: TXWindow; Mask: PtrInt): LongInt; cdecl;
    InternAtom: function(Display: PXDisplay; Name: PAnsiChar; OnlyIfExists: LongInt): TXAtom; cdecl;
    SetWMProtocols: function(Display: PXDisplay; Window: TXWindow; Protocols: Pointer;
      Count: LongInt): LongInt; cdecl;
    NextEvent: function(Display: PXDisplay; out Event: TXEvent): LongInt; cdecl;
    DrawString: function(Display: PXDisplay; Window: TXWindow; GC: Pointer; X, Y: LongInt;
      Text: PAnsiChar; Count: LongInt): LongInt; cdecl;
    ConfigureWindow: function(Display: PXDisplay; Window: TXWindow; Mask: LongWord;
      Values: PXWindowChanges): LongInt; cdecl;
    ChangeProperty: function(Display: PXDisplay; Window: TXWindow; Prop, PropType: TXAtom;
      Format, Mode: LongInt; Data: Pointer; Count: LongInt): LongInt; cdecl;
    GetInputFocus: function(Display: PXDisplay; out Focus: TXWindow; out RevertTo: LongInt): LongInt;
      cdecl;
    QueryTree: function(Display: PXDisplay; Window: TXWindow; out Root, Parent: TXWindow;
      out Children: Pointer; out Count: LongWord): LongInt; cdecl;
    Free: function(Data: Pointer): LongInt; cdecl;
    SetInputFocus: function(Display: PXDisplay; Focus: TXWindow; RevertTo: LongInt;
      Time: PtrUInt): LongInt; cdecl;
    SendEvent: function(Display: PXDisplay; Window: TXWindow; Propagate: LongInt; Mask: PtrInt;
      var Event: TXEvent): LongInt; cdecl;
    Flush: function(Display: PXDisplay): LongInt; cdecl;
  end;

{ False when the library is not there. X11 may only be used after True. }
function HasX11: Boolean;

{ These have the names and the parameters of the unit xlib, for the sources of CEF4Delphi. }
function XConfigureWindow(Display: PXDisplay; Window: TXWindow; Mask: LongWord;
  Values: PXWindowChanges): LongInt;
function XInternAtom(Display: PXDisplay; Name: PAnsiChar; OnlyIfExists: Boolean): TXAtom;
function XChangeProperty(Display: PXDisplay; Window: TXWindow; Prop, PropType: TXAtom;
  Format, Mode: LongInt; Data: Pointer; Count: LongInt): LongInt;
function XSetInputFocus(Display: PXDisplay; Focus: TXWindow; RevertTo: LongInt;
  Time: PtrUInt): LongInt;
{ Asks Window to take the keys itself, as a window manager does. The window of a toolkit then gives
  them to the one that it has for them. }
procedure XAskToTakeFocus(Display: PXDisplay; Window: TXWindow);

var
  X11: TX11;
{$endif}

implementation

{$ifdef LINUX}
uses
  dynlibs;

var
  Tried, Complete: Boolean;
  gdk_error_trap_push: procedure; cdecl;
  gdk_error_trap_pop_ignored: procedure; cdecl;

function HasX11: Boolean;
var
  Lib: TLibHandle;

  function Find(const Name: string): Pointer;
  begin
    Result := GetProcAddress(Lib, Name);
    if Result = nil then
      Complete := False;
  end;

begin
  if not Tried then
  begin
    Tried := True;
    Lib := LoadLibrary('libgdk-3.so.0');
    if Lib <> NilHandle then
    begin
      Pointer(gdk_error_trap_push) := GetProcAddress(Lib, 'gdk_error_trap_push');
      Pointer(gdk_error_trap_pop_ignored) := GetProcAddress(Lib, 'gdk_error_trap_pop_ignored');
    end;
    Lib := LoadLibrary('libX11.so.6');
    if Lib <> NilHandle then
    begin
      Complete := True;
      Pointer(X11.OpenDisplay) := Find('XOpenDisplay');
      Pointer(X11.CloseDisplay) := Find('XCloseDisplay');
      Pointer(X11.DefaultScreen) := Find('XDefaultScreen');
      Pointer(X11.DefaultVisual) := Find('XDefaultVisual');
      Pointer(X11.VisualIDFromVisual) := Find('XVisualIDFromVisual');
      Pointer(X11.RootWindow) := Find('XRootWindow');
      Pointer(X11.BlackPixel) := Find('XBlackPixel');
      Pointer(X11.WhitePixel) := Find('XWhitePixel');
      Pointer(X11.DefaultGC) := Find('XDefaultGC');
      Pointer(X11.CreateSimpleWindow) := Find('XCreateSimpleWindow');
      Pointer(X11.DestroyWindow) := Find('XDestroyWindow');
      Pointer(X11.MapWindow) := Find('XMapWindow');
      Pointer(X11.StoreName) := Find('XStoreName');
      Pointer(X11.SelectInput) := Find('XSelectInput');
      Pointer(X11.InternAtom) := Find('XInternAtom');
      Pointer(X11.SetWMProtocols) := Find('XSetWMProtocols');
      Pointer(X11.NextEvent) := Find('XNextEvent');
      Pointer(X11.DrawString) := Find('XDrawString');
      Pointer(X11.ConfigureWindow) := Find('XConfigureWindow');
      Pointer(X11.ChangeProperty) := Find('XChangeProperty');
      Pointer(X11.GetInputFocus) := Find('XGetInputFocus');
      Pointer(X11.QueryTree) := Find('XQueryTree');
      Pointer(X11.Free) := Find('XFree');
      Pointer(X11.SetInputFocus) := Find('XSetInputFocus');
      Pointer(X11.SendEvent) := Find('XSendEvent');
      Pointer(X11.Flush) := Find('XFlush');
    end;
  end;
  Result := Complete;
end;

{ The windows of Chromium belong to it, and may be gone by now. GTK would end the program when the
  X server complains. }
procedure BeginRequest;
begin
  if Assigned(gdk_error_trap_push) and Assigned(gdk_error_trap_pop_ignored) then
    gdk_error_trap_push();
end;

procedure EndRequest(Display: PXDisplay);
begin
  { Nobody else may send what waits for the server. }
  X11.Flush(Display);
  if Assigned(gdk_error_trap_push) and Assigned(gdk_error_trap_pop_ignored) then
    gdk_error_trap_pop_ignored();
end;

function XConfigureWindow(Display: PXDisplay; Window: TXWindow; Mask: LongWord;
  Values: PXWindowChanges): LongInt;
begin
  Result := 0;
  if not HasX11 then
    Exit;
  BeginRequest;
  Result := X11.ConfigureWindow(Display, Window, Mask, Values);
  EndRequest(Display);
end;

function XInternAtom(Display: PXDisplay; Name: PAnsiChar; OnlyIfExists: Boolean): TXAtom;
begin
  Result := 0;
  if HasX11 then
    Result := X11.InternAtom(Display, Name, Ord(OnlyIfExists));
end;

function XChangeProperty(Display: PXDisplay; Window: TXWindow; Prop, PropType: TXAtom;
  Format, Mode: LongInt; Data: Pointer; Count: LongInt): LongInt;
begin
  Result := 0;
  if not HasX11 then
    Exit;
  BeginRequest;
  Result := X11.ChangeProperty(Display, Window, Prop, PropType, Format, Mode, Data, Count);
  EndRequest(Display);
end;

function XSetInputFocus(Display: PXDisplay; Focus: TXWindow; RevertTo: LongInt;
  Time: PtrUInt): LongInt;
begin
  Result := 0;
  if not HasX11 then
    Exit;
  BeginRequest;
  Result := X11.SetInputFocus(Display, Focus, RevertTo, Time);
  EndRequest(Display);
end;

procedure XAskToTakeFocus(Display: PXDisplay; Window: TXWindow);
var
  Event: TXEvent;
begin
  if not HasX11 then
    Exit;
  { An XClientMessageEvent. Each of its fields takes the room of a pointer: type, serial,
    send_event, display, window, message_type, format, and five numbers. }
  FillChar(Event, SizeOf(Event), 0);
  Event._type := ClientMessage;
  Event.pad[4] := PtrInt(Window);
  Event.pad[5] := PtrInt(X11.InternAtom(Display, 'WM_PROTOCOLS', 0));
  PLongInt(@Event.pad[6])^ := 32;
  Event.pad[7] := PtrInt(X11.InternAtom(Display, 'WM_TAKE_FOCUS', 0));
  Event.pad[8] := CurrentTime;
  BeginRequest;
  X11.SendEvent(Display, Window, 0, 0, Event);
  EndRequest(Display);
end;
{$endif}

end.

{ What CEF4Delphi asks of the system when it is compiled for Arti Studio. Nothing here uses the
  VCL, so that the helper programs stay small. uCEFArtiVcl has the part for the VCL.

  This unit is not part of CEF4Delphi. It belongs to its package for Arti Studio, and has the same
  license. See LICENSE.md. }
unit uCEFArti;

{$mode objfpc}{$H+}
{$ifdef DARWIN}{$modeswitch objectivec1}{$endif}

interface

uses
  {$ifdef DARWIN}CocoaAll,{$endif} SysUtils, uCEFTypes;

{ The native window of the widget with this hint: an NSView on macOS, an X11 window on Linux, or
  zero. The hint is the only thing that the VCL hands on to the system and that can be read again. }
function CefWindowWithHint(const Hint: string): TCefWindowHandle;

{$ifdef DARWIN}
{ The NSView of a TWidget, which the backend for Cocoa tells of each of its views. Known is False
  for a VCL whose views do not tell. }
function CefViewOfWidget(Widget: Pointer; out Known: Boolean): TCefWindowHandle;
{$endif}

{ How many pixels of the screen a pixel of the VCL has }
function CefScreenScale: Single;

{ The number that the keyboard gives the key whose event is under way. Zero when there is none. }
function CefNativeKeyCode: Integer;

{ Tells the user something before there is a window, or without one }
procedure CefShowError(const Text: string);

{ Free Pascal lets a division by zero and the like stop the program. It turns that on in a thread
  of Chromium too, once the thread calls Pascal for the first time. Chromium divides by zero where
  a picture is transparent, and a page with such an icon ended the program. This keeps it off in
  the threads that come to Pascal from now on. SetExceptionMask is only for the thread that calls. }
procedure CefQuietThreads;

{$ifdef DARWIN}
{ Chromium asks the application object whether it is handling an event. This teaches that of the
  VCL to answer. Call it before GlobalCEFApp.StartMainProcess. The name is that of the function
  for Lazarus. }
procedure AddCrDelegate;

{ Chromium makes an event of macOS from the one for a key. Without the characters it takes that for
  a change of Shift and the like, and the key does nothing. This adds them, and the number of the
  key, from the event that is under way, or for the usual keys when a program has pressed one. }
procedure CefCompleteKey(var Event: TCefKeyEvent);

{ For the helper programs of the bundle: locks the program up in the sandbox of Chromium. Call it
  first of all. Returns False when that fails, and the program should end then. }
function CefEnterSandbox: Boolean;
{ At the very end }
procedure CefLeaveSandbox;
{$endif}

{$ifdef LINUX}
{ The connection of GTK with the X server, or nil }
function CefDefaultXDisplay: Pointer;

{ The X server gives the keys to the window of Chromium once the user has clicked in it, and GTK
  hears nothing of that. When another control gets the focus, this gives the keys back to the form
  that has the window Parent of a control. Nothing happens when another program has them. }
procedure CefTakeKeysBack(Parent: TCefWindowHandle);
{ Gives the keys to the window of Chromium }
procedure CefGiveKeys(Browser: TCefWindowHandle);

{ True when the keys go to the form that has the window Parent of a control, but not to that control }
function CefMissesKeys(Parent: TCefWindowHandle): Boolean;

type
  TCefKeysCallback = procedure(Data: Pointer);

{ Calls Callback when the form that has the window Parent of a control gets the keys. The window
  manager gives them to it when the user clicks in the form or comes back to it, and takes them
  away from Chromium. }
procedure CefWatchKeys(Parent: TCefWindowHandle; Callback: TCefKeysCallback; Data: Pointer);
procedure CefUnwatchKeys(Data: Pointer);

{ Chromium adds a source of its own to the event loop of GTK. While Chromium is not at work, that
  source says that there is something to do, and the loop never sleeps. Call this before and after
  cef_initialize. Then the source keeps quiet, unless CefAtWork is True. }
procedure CefBeforeSources;
procedure CefAfterSources;

{ The VCL sees every event of GTK before GTK does, and Chromium takes that place from it. Call this
  before cef_initialize and after everything that Chromium does, and both get what is theirs. }
procedure CefShareEvents;

var
  CefAtWork: Boolean = False;
{$endif}

implementation

uses
  Math, dynlibs{$ifdef DARWIN}, MacOSAll, uCEFMacOSConstants{$endif}
  {$ifdef LINUX}, Classes, uCEFArtiX11{$endif};

var
  ThreadsAreQuiet: Boolean = False;
  OldThreadInit: procedure = nil;

{ InitThread of Free Pascal calls this after SysInitFPU, which has set the exceptions. }
procedure QuietThread;
begin
  if Assigned(OldThreadInit) then
    OldThreadInit();
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow,
    exPrecision]);
end;

procedure CefQuietThreads;
var
  Manager: TUnicodeStringManager;
begin
  if ThreadsAreQuiet then
    Exit;
  ThreadsAreQuiet := True;
  GetUnicodeStringManager(Manager);
  OldThreadInit := Manager.ThreadInitProc;
  Manager.ThreadInitProc := @QuietThread;
  SetUnicodeStringManager(Manager);
end;

{$ifdef DARWIN}
type
  { What the VCL adds to the views of Cocoa }
  VclViews = objccategory external (NSView)
    function vclWidget: Pointer; message 'vclWidget';
  end;

function FindViewOf(View: NSView; Widget: Pointer): NSView;
var
  I: Integer;
begin
  if View.vclWidget = Widget then
  begin
    { A memo is a text in a view that scrolls it, and the control is both. }
    if (View.enclosingScrollView <> nil) and (View.enclosingScrollView.documentView = View) then
      Exit(View.enclosingScrollView);
    Exit(View);
  end;
  for I := 0 to Integer(View.subviews.count) - 1 do
  begin
    Result := FindViewOf(NSView(View.subviews.objectAtIndex(I)), Widget);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function CefViewOfWidget(Widget: Pointer; out Known: Boolean): TCefWindowHandle;
var
  Pool: NSAutoreleasePool;
  Windows: NSArray;
  View: NSView;
  I: Integer;
begin
  Result := 0;
  Known := True;
  Pool := NSAutoreleasePool.alloc.init;
  try
    Windows := NSApplication.sharedApplication.windows;
    for I := 0 to Integer(Windows.count) - 1 do
    begin
      View := NSWindow(Windows.objectAtIndex(I)).contentView;
      if View = nil then
        Continue;
      Known := View.respondsToSelector(objcselector('vclWidget'));
      if not Known then
        Exit;
      View := FindViewOf(View, Widget);
      if View <> nil then
        Exit(TCefWindowHandle(PtrUInt(View)));
    end;
  finally
    Pool.release;
  end;
end;

function FindView(View: NSView; const Mark: NSString): NSView;
var
  I: Integer;
begin
  if (View.toolTip <> nil) and View.toolTip.isEqualToString(Mark) then
    Exit(View);
  for I := 0 to Integer(View.subviews.count) - 1 do
  begin
    Result := FindView(NSView(View.subviews.objectAtIndex(I)), Mark);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function CefWindowWithHint(const Hint: string): TCefWindowHandle;
var
  Pool: NSAutoreleasePool;
  Text: NSString;
  Windows: NSArray;
  View: NSView;
  I: Integer;
begin
  Result := 0;
  Pool := NSAutoreleasePool.alloc.init;
  try
    Text := NSString.stringWithUTF8String(PAnsiChar(Hint));
    Windows := NSApplication.sharedApplication.windows;
    for I := 0 to Integer(Windows.count) - 1 do
    begin
      View := NSWindow(Windows.objectAtIndex(I)).contentView;
      if View = nil then
        Continue;
      View := FindView(View, Text);
      if View <> nil then
        Exit(TCefWindowHandle(PtrUInt(View)));
    end;
  finally
    Pool.release;
  end;
end;
{$endif}

{$ifdef LINUX}
type
  PGList = ^TGList;
  TGList = record
    Data: Pointer;
    Next, Prev: PGList;
  end;
  TGtkCallback = procedure(Widget, Data: Pointer); cdecl;

  { The search goes through the callbacks of GTK. }
  PSearch = ^TSearch;
  TSearch = record
    Mark: string;
    Found: Pointer;
  end;

var
  GtkKnown: Boolean;
  gtk_window_list_toplevels: function: PGList; cdecl;
  gtk_container_get_type: function: PtrUInt; cdecl;
  gtk_container_forall: procedure(Container: Pointer; Callback: TGtkCallback; Data: Pointer); cdecl;
  gtk_widget_get_tooltip_text: function(Widget: Pointer): PAnsiChar; cdecl;
  gtk_widget_get_window: function(Widget: Pointer): Pointer; cdecl;
  gtk_widget_realize: procedure(Widget: Pointer); cdecl;
  gdk_x11_window_get_xid: function(Window: Pointer): PtrUInt; cdecl;
  gdk_x11_window_get_type: function: PtrUInt; cdecl;
  gdk_x11_get_default_xdisplay: function: Pointer; cdecl;
  gdk_x11_display_get_type: function: PtrUInt; cdecl;
  gdk_display_get_default: function: Pointer; cdecl;
  gdk_get_default_root_window: function: Pointer; cdecl;
  gdk_window_get_scale_factor: function(Window: Pointer): Integer; cdecl;
  gdk_event_get_keycode: function(Event: Pointer; out Code: Word): Integer; cdecl;
  gdk_event_free: procedure(Event: Pointer); cdecl;
  gtk_get_current_event: function: Pointer; cdecl;
  g_type_check_instance_is_a: function(Instance: Pointer; IsType: PtrUInt): Integer; cdecl;
  g_list_free: procedure(List: PGList); cdecl;
  g_free: procedure(Memory: Pointer); cdecl;
  gtk_widget_set_visual: procedure(Widget, Visual: Pointer); cdecl;
  gtk_widget_unrealize: procedure(Widget: Pointer); cdecl;
  gtk_widget_hide: procedure(Widget: Pointer); cdecl;
  gtk_widget_show: procedure(Widget: Pointer); cdecl;
  gtk_widget_get_visible: function(Widget: Pointer): Integer; cdecl;
  gdk_window_get_visual: function(Window: Pointer): Pointer; cdecl;
  gdk_screen_get_default: function: Pointer; cdecl;
  gdk_x11_window_lookup_for_display: function(Display: Pointer; Id: PtrUInt): Pointer; cdecl;
  gdk_window_get_toplevel: function(Window: Pointer): Pointer; cdecl;
  gdk_window_add_filter: procedure(Window, Filter, Data: Pointer); cdecl;
  g_object_get_data: function(Instance: Pointer; Key: PAnsiChar): Pointer; cdecl;
  g_object_set_data: procedure(Instance: Pointer; Key: PAnsiChar; Data: Pointer); cdecl;
  gdk_x11_screen_lookup_visual: function(Screen: Pointer; Id: PtrUInt): Pointer; cdecl;

{ The same libraries that the VCL has loaded. In a test without a screen there are none. }
function HasGtk: Boolean;
var
  Gtk, Gdk, GObject, GLib: TLibHandle;
begin
  if not GtkKnown then
  begin
    GtkKnown := True;
    Gtk := LoadLibrary('libgtk-3.so.0');
    Gdk := LoadLibrary('libgdk-3.so.0');
    GObject := LoadLibrary('libgobject-2.0.so.0');
    GLib := LoadLibrary('libglib-2.0.so.0');
    if (Gtk <> NilHandle) and (Gdk <> NilHandle) and (GObject <> NilHandle) and
      (GLib <> NilHandle) then
    begin
      Pointer(gtk_window_list_toplevels) := GetProcAddress(Gtk, 'gtk_window_list_toplevels');
      Pointer(gtk_container_get_type) := GetProcAddress(Gtk, 'gtk_container_get_type');
      Pointer(gtk_container_forall) := GetProcAddress(Gtk, 'gtk_container_forall');
      Pointer(gtk_widget_get_tooltip_text) := GetProcAddress(Gtk, 'gtk_widget_get_tooltip_text');
      Pointer(gtk_widget_get_window) := GetProcAddress(Gtk, 'gtk_widget_get_window');
      Pointer(gtk_widget_realize) := GetProcAddress(Gtk, 'gtk_widget_realize');
      Pointer(gdk_x11_window_get_type) := GetProcAddress(Gdk, 'gdk_x11_window_get_type');
      Pointer(gdk_x11_get_default_xdisplay) := GetProcAddress(Gdk, 'gdk_x11_get_default_xdisplay');
      Pointer(gdk_x11_display_get_type) := GetProcAddress(Gdk, 'gdk_x11_display_get_type');
      Pointer(gdk_display_get_default) := GetProcAddress(Gdk, 'gdk_display_get_default');
      Pointer(gdk_get_default_root_window) := GetProcAddress(Gdk, 'gdk_get_default_root_window');
      Pointer(gdk_window_get_scale_factor) := GetProcAddress(Gdk, 'gdk_window_get_scale_factor');
      Pointer(gdk_event_get_keycode) := GetProcAddress(Gdk, 'gdk_event_get_keycode');
      Pointer(gdk_event_free) := GetProcAddress(Gdk, 'gdk_event_free');
      Pointer(gtk_get_current_event) := GetProcAddress(Gtk, 'gtk_get_current_event');
      Pointer(g_type_check_instance_is_a) :=
        GetProcAddress(GObject, 'g_type_check_instance_is_a');
      Pointer(g_list_free) := GetProcAddress(GLib, 'g_list_free');
      Pointer(g_free) := GetProcAddress(GLib, 'g_free');
      Pointer(gtk_widget_set_visual) := GetProcAddress(Gtk, 'gtk_widget_set_visual');
      Pointer(gtk_widget_unrealize) := GetProcAddress(Gtk, 'gtk_widget_unrealize');
      Pointer(gtk_widget_hide) := GetProcAddress(Gtk, 'gtk_widget_hide');
      Pointer(gtk_widget_show) := GetProcAddress(Gtk, 'gtk_widget_show');
      Pointer(gtk_widget_get_visible) := GetProcAddress(Gtk, 'gtk_widget_get_visible');
      Pointer(gdk_window_get_visual) := GetProcAddress(Gdk, 'gdk_window_get_visual');
      Pointer(gdk_screen_get_default) := GetProcAddress(Gdk, 'gdk_screen_get_default');
      Pointer(gdk_x11_window_lookup_for_display) :=
        GetProcAddress(Gdk, 'gdk_x11_window_lookup_for_display');
      Pointer(gdk_window_add_filter) := GetProcAddress(Gdk, 'gdk_window_add_filter');
      Pointer(g_object_get_data) := GetProcAddress(GObject, 'g_object_get_data');
      Pointer(g_object_set_data) := GetProcAddress(GObject, 'g_object_set_data');
      Pointer(gdk_window_get_toplevel) := GetProcAddress(Gdk, 'gdk_window_get_toplevel');
      Pointer(gdk_x11_screen_lookup_visual) :=
        GetProcAddress(Gdk, 'gdk_x11_screen_lookup_visual');
      { Last, because a GDK without X11 does not have it }
      Pointer(gdk_x11_window_get_xid) := GetProcAddress(Gdk, 'gdk_x11_window_get_xid');
    end;
  end;
  Result := (gdk_x11_window_get_xid <> nil) and (gdk_display_get_default() <> nil);
end;

procedure SearchWidget(Widget, Data: Pointer); cdecl;
var
  Search: PSearch absolute Data;
  Text: PAnsiChar;
begin
  if Search^.Found <> nil then
    Exit;
  Text := gtk_widget_get_tooltip_text(Widget);
  if Text <> nil then
  begin
    if Search^.Mark = Text then
      Search^.Found := Widget;
    g_free(Text);
  end;
  if (Search^.Found = nil) and
    (g_type_check_instance_is_a(Widget, gtk_container_get_type()) <> 0) then
    gtk_container_forall(Widget, @SearchWidget, Data);
end;

{ GTK gives its windows a kind of pixels that suits OpenGL. Chromium can put its window only into
  one with the usual pixels of the screen, so this one is made again with those. }
procedure UseDefaultVisual(Widget: Pointer);
var
  Display, Visual: Pointer;
  Shown: Boolean;
begin
  gtk_widget_realize(Widget);
  Display := CefDefaultXDisplay;
  if (Display = nil) or not HasX11 then
    Exit;
  Visual := gdk_x11_screen_lookup_visual(gdk_screen_get_default(),
    X11.VisualIDFromVisual(X11.DefaultVisual(Display, X11.DefaultScreen(Display))));
  if gdk_window_get_visual(gtk_widget_get_window(Widget)) = Visual then
    Exit;
  Shown := gtk_widget_get_visible(Widget) <> 0;
  gtk_widget_hide(Widget);
  gtk_widget_unrealize(Widget);
  gtk_widget_set_visual(Widget, Visual);
  gtk_widget_realize(Widget);
  if Shown then
    gtk_widget_show(Widget);
end;

function CefWindowWithHint(const Hint: string): TCefWindowHandle;
var
  List, Item: PGList;
  Search: TSearch;
  Window: Pointer;
begin
  Result := 0;
  if not HasGtk then
    Exit;
  Search.Mark := Hint;
  Search.Found := nil;
  List := gtk_window_list_toplevels();
  Item := List;
  while (Item <> nil) and (Search.Found = nil) do
  begin
    SearchWidget(Item^.Data, @Search);
    Item := Item^.Next;
  end;
  g_list_free(List);
  if Search.Found = nil then
    Exit;
  UseDefaultVisual(Search.Found);
  Window := gtk_widget_get_window(Search.Found);
  if (Window <> nil) and
    (g_type_check_instance_is_a(Window, gdk_x11_window_get_type()) <> 0) then
    Result := gdk_x11_window_get_xid(Window);
end;

function CefDefaultXDisplay: Pointer;
begin
  Result := nil;
  if HasGtk and (g_type_check_instance_is_a(gdk_display_get_default(),
    gdk_x11_display_get_type()) <> 0) then
    Result := gdk_x11_get_default_xdisplay();
end;

{ Whether the keys go to Window or to something in it }
function HasKeys(Window: TXWindow): Boolean;
var
  Display, Children: Pointer;
  Focus, Root, Above: TXWindow;
  Revert: LongInt;
  Count: LongWord;
begin
  Result := False;
  Display := CefDefaultXDisplay;
  if (Window = 0) or (Display = nil) or not HasX11 then
    Exit;
  X11.GetInputFocus(Display, Focus, Revert);
  { None and PointerRoot are not windows. }
  while (Focus > 1) and (Focus <> Window) do
  begin
    if X11.QueryTree(Display, Focus, Root, Above, Children, Count) = 0 then
      Exit;
    if Children <> nil then
      X11.Free(Children);
    Focus := Above;
  end;
  Result := Focus = Window;
end;

function FormWindow(Parent: TCefWindowHandle): Pointer;
begin
  Result := nil;
  if (Parent = 0) or (CefDefaultXDisplay = nil) then
    Exit;
  Result := gdk_x11_window_lookup_for_display(gdk_display_get_default(), Parent);
  if Result <> nil then
    Result := gdk_window_get_toplevel(Result);
end;

procedure CefTakeKeysBack(Parent: TCefWindowHandle);
var
  Form: Pointer;
begin
  Form := FormWindow(Parent);
  if (Form = nil) or not HasKeys(Parent) then
    Exit;
  XSetInputFocus(CefDefaultXDisplay, gdk_x11_window_get_xid(Form), RevertToParent, CurrentTime);
  { While the form itself has the keys, the X server sends them to the window under the pointer,
    which may be Chromium's. GTK has a hidden window for them, and uses it when it is asked. }
  XAskToTakeFocus(CefDefaultXDisplay, gdk_x11_window_get_xid(Form));
end;

procedure CefGiveKeys(Browser: TCefWindowHandle);
var
  Display: Pointer;
begin
  Display := CefDefaultXDisplay;
  if (Browser <> 0) and (Display <> nil) then
    XSetInputFocus(Display, Browser, RevertToParent, CurrentTime);
end;

function CefMissesKeys(Parent: TCefWindowHandle): Boolean;
var
  Form: Pointer;
begin
  Form := FormWindow(Parent);
  Result := (Form <> nil) and HasKeys(gdk_x11_window_get_xid(Form)) and
    not HasKeys(Parent);
end;

type
  { The start of XGenericEventCookie, which is also that of every other event }
  PXCookie = ^TXCookie;
  TXCookie = record
    Kind: LongInt;
    Serial: PtrUInt;
    SendEvent: LongInt;
    Display: Pointer;
    Extension, SubKind: LongInt;
  end;

const
  { The same number in the X server and in its extension for input, from which GTK has it }
  FocusIn = 9;
  GenericEvent = 35;

var
  Watchers: array of record
    Callback: TCefKeysCallback;
    Data: Pointer;
  end;

{ A filter of GDK for the events of a form. It only looks. }
function SeeEvent(Event: PXCookie; GdkEvent, Data: Pointer): Integer; cdecl;
var
  I: Integer;
begin
  Result := 0;
  if (Event^.Kind = FocusIn) or ((Event^.Kind = GenericEvent) and (Event^.SubKind = FocusIn)) then
    for I := 0 to High(Watchers) do
      Watchers[I].Callback(Watchers[I].Data);
end;

procedure CefWatchKeys(Parent: TCefWindowHandle; Callback: TCefKeysCallback; Data: Pointer);
var
  Form: Pointer;
begin
  Form := FormWindow(Parent);
  if Form = nil then
    Exit;
  if g_object_get_data(Form, 'arti-cef-keys') = nil then
  begin
    g_object_set_data(Form, 'arti-cef-keys', @SeeEvent);
    gdk_window_add_filter(Form, @SeeEvent, nil);
  end;
  CefUnwatchKeys(Data);
  SetLength(Watchers, Length(Watchers) + 1);
  Watchers[High(Watchers)].Callback := Callback;
  Watchers[High(Watchers)].Data := Data;
end;

procedure CefUnwatchKeys(Data: Pointer);
var
  I: Integer;
begin
  for I := 0 to High(Watchers) do
    if Watchers[I].Data = Data then
    begin
      Watchers[I] := Watchers[High(Watchers)];
      SetLength(Watchers, High(Watchers));
      Exit;
    end;
end;

type
  TEventHandler = procedure(Event, Data: Pointer); cdecl;
  PEventHandler = ^TEventHandler;
  { The start of GdkEventAny }
  PGdkEvent = ^TGdkEvent;
  TGdkEvent = record
    Kind: LongInt;
    Window: Pointer;
  end;

const
  GDK_KEY_PRESS = 8;
  GDK_KEY_RELEASE = 9;
  GDK_WINDOW_FOREIGN = 4;

var
  { Where GDK keeps the one that gets the events. It has no function that tells. }
  HandlerPlace: PEventHandler;
  HandlerSearched: Boolean;
  VclHandler, ChromiumHandler: TEventHandler;
  gdk_event_handler_set: procedure(Handler, Data, Destroy: Pointer); cdecl;
  gdk_window_get_window_type: function(Window: Pointer): Integer; cdecl;

{ Chromium has its input methods work with the keys of its own windows, which GTK calls foreign. }
procedure ShareEvent(Event, Data: Pointer); cdecl;
begin
  with PGdkEvent(Event)^ do
    if Assigned(ChromiumHandler) and ((Kind = GDK_KEY_PRESS) or (Kind = GDK_KEY_RELEASE)) and
      (Window <> nil) and (gdk_window_get_window_type(Window) = GDK_WINDOW_FOREIGN) then
      ChromiumHandler(Event, Data)
    else
      VclHandler(Event, Data);
end;

{ Sets a handler and looks which variable of the library has it now. A copy of the variables from
  before then tells who had been there. }
procedure FindHandler;
var
  Maps: Text;
  Areas: array of record
    Start: PPointer;
    Copy: array of Pointer;
  end;
  Gdk: TLibHandle;
  Line, Range: string;
  I, J: Integer;
  First, Last, End_: PtrUInt;
  Mine: Boolean;
begin
  HandlerSearched := True;
  Gdk := LoadLibrary('libgdk-3.so.0');
  Pointer(gdk_event_handler_set) := GetProcAddress(Gdk, 'gdk_event_handler_set');
  Pointer(gdk_window_get_window_type) := GetProcAddress(Gdk, 'gdk_window_get_window_type');
  if not Assigned(gdk_event_handler_set) or not Assigned(gdk_window_get_window_type) then
    Exit;
  Areas := nil;
  Assign(Maps, '/proc/self/maps');
  {$push}{$I-}
  Reset(Maps);
  {$pop}
  if IOResult = 0 then
  begin
    End_ := 0;
    while not Eof(Maps) do
    begin
      { 7f12a000-7f12b000 rw-p 00000000 08:01 1234  /usr/lib/libgdk-3.so.0 }
      ReadLn(Maps, Line);
      J := Pos(' ', Line);
      Range := System.Copy(Line, 1, J - 1);
      First := StrToQWord('$' + System.Copy(Range, 1, Pos('-', Range) - 1));
      Last := StrToQWord('$' + System.Copy(Range, Pos('-', Range) + 1, MaxInt));
      { The variables that begin with zero follow right after, without a name. }
      Mine := (Pos('/libgdk-3.so', Line) > 0) or (First = End_) and (Pos('/', Line) = 0) and
        (Pos('[', Line) = 0);
      if not Mine then
        Continue;
      End_ := Last;
      if System.Copy(Line, J + 1, 2) <> 'rw' then
        Continue;
      SetLength(Areas, Length(Areas) + 1);
      Areas[High(Areas)].Start := PPointer(First);
      SetLength(Areas[High(Areas)].Copy, (Last - First) div SizeOf(Pointer));
      Move(Pointer(First)^, Areas[High(Areas)].Copy[0], Last - First);
    end;
    Close(Maps);
  end;
  gdk_event_handler_set(@ShareEvent, nil, nil);
  for I := 0 to High(Areas) do
    for J := 0 to High(Areas[I].Copy) do
      if (Areas[I].Start[J] = Pointer(@ShareEvent)) and (Areas[I].Copy[J] <> nil) then
      begin
        HandlerPlace := PEventHandler(Areas[I].Start + J);
        Pointer(VclHandler) := Areas[I].Copy[J];
        Exit;
      end;
  { Not a GDK that this knows. The VCL then misses events, as it would without this. }
  Pointer(VclHandler) := GetProcAddress(LoadLibrary('libgtk-3.so.0'), 'gtk_main_do_event');
end;

procedure CefShareEvents;
begin
  if not HandlerSearched and HasGtk then
    FindHandler;
  if (HandlerPlace = nil) or (Pointer(HandlerPlace^) = Pointer(@ShareEvent)) then
    Exit;
  ChromiumHandler := HandlerPlace^;
  gdk_event_handler_set(@ShareEvent, nil, nil);
end;

type
  { The start of GSource, and GSourceFuncs. The layout of both is part of the ABI of GLib. }
  PGSourceFuncs = ^TGSourceFuncs;
  TGSourceFuncs = record
    Prepare: function(Source: Pointer; Timeout: PInteger): Integer; cdecl;
    Check, Dispatch, Finalize, ClosureCallback, ClosureMarshal: Pointer;
  end;
  PGSource = ^TGSource;
  TGSource = record
    CallbackData, CallbackFuncs: Pointer;
    SourceFuncs: PGSourceFuncs;
  end;

  { Takes the place of the functions of a source. It is never freed, because the source may live
    as long as the program. }
  PQuietFuncs = ^TQuietFuncs;
  TQuietFuncs = record
    Funcs: TGSourceFuncs;
    Original: PGSourceFuncs;
  end;

var
  FirstSource: Cardinal;
  g_idle_add: function(Func, Data: Pointer): Cardinal; cdecl;
  g_source_remove: function(Id: Cardinal): Integer; cdecl;
  g_main_context_find_source_by_id: function(Context: Pointer; Id: Cardinal): PGSource; cdecl;

function Nothing(Data: Pointer): Integer; cdecl;
begin
  Result := 0;
end;

{ The numbers of the sources go up. }
function NextSource: Cardinal;
begin
  Result := g_idle_add(@Nothing, nil);
  g_source_remove(Result);
end;

function QuietPrepare(Source: Pointer; Timeout: PInteger): Integer; cdecl;
var
  Original: PGSourceFuncs;
begin
  Original := PQuietFuncs(PGSource(Source)^.SourceFuncs)^.Original;
  if not Assigned(Original^.Prepare) then
    Exit(0);
  Result := Original^.Prepare(Source, Timeout);
  if (Result = 0) and not CefAtWork and (Timeout <> nil) and (Timeout^ = 0) then
    Timeout^ := -1;
end;

procedure CefBeforeSources;
var
  GLib: TLibHandle;
begin
  FirstSource := 0;
  GLib := LoadLibrary('libglib-2.0.so.0');
  if GLib = NilHandle then
    Exit;
  Pointer(g_idle_add) := GetProcAddress(GLib, 'g_idle_add');
  Pointer(g_source_remove) := GetProcAddress(GLib, 'g_source_remove');
  Pointer(g_main_context_find_source_by_id) :=
    GetProcAddress(GLib, 'g_main_context_find_source_by_id');
  FirstSource := NextSource;
end;

procedure CefAfterSources;
var
  Id: Cardinal;
  Source: PGSource;
  Quiet: PQuietFuncs;
begin
  if FirstSource = 0 then
    Exit;
  for Id := FirstSource + 1 to NextSource do
  begin
    Source := g_main_context_find_source_by_id(nil, Id);
    if (Source = nil) or (Source^.SourceFuncs = nil) or
      not Assigned(Source^.SourceFuncs^.Prepare) then
      Continue;
    New(Quiet);
    Quiet^.Funcs := Source^.SourceFuncs^;
    Quiet^.Funcs.Prepare := @QuietPrepare;
    Quiet^.Original := Source^.SourceFuncs;
    Source^.SourceFuncs := @Quiet^.Funcs;
  end;
end;
{$endif}

{$if not defined(DARWIN) and not defined(LINUX)}
function CefWindowWithHint(const Hint: string): TCefWindowHandle;
begin
  Result := 0;
end;
{$endif}


function CefScreenScale: Single;
begin
  {$ifdef DARWIN}
  Result := 1;
  if NSScreen.mainScreen <> nil then
    Result := NSScreen.mainScreen.backingScaleFactor;
  {$else}
  Result := 1;
  {$ifdef LINUX}
  if HasGtk then
    Result := gdk_window_get_scale_factor(gdk_get_default_root_window());
  {$endif}
  {$endif}
end;

function CefNativeKeyCode: Integer;
{$ifdef DARWIN}
var
  Event: NSEvent;
begin
  Result := 0;
  Event := NSApplication.sharedApplication.currentEvent;
  if (Event <> nil) and ((Event.type_ = NSKeyDown) or (Event.type_ = NSKeyUp)) then
    Result := Event.keyCode;
end;
{$else}
{$ifdef LINUX}
var
  Event: Pointer;
  Code: Word;
{$endif}
begin
  Result := 0;
  {$ifdef LINUX}
  if not HasGtk then
    Exit;
  Event := gtk_get_current_event();
  if Event = nil then
    Exit;
  Code := 0;
  if gdk_event_get_keycode(Event, Code) <> 0 then
    Result := Code;
  gdk_event_free(Event);
  {$endif}
end;
{$endif}

{$ifdef DARWIN}
procedure CefCompleteKey(var Event: TCefKeyEvent);

  procedure SetKey(Number: Integer; Character: Word);
  begin
    Event.native_key_code := Number;
    Event.character := System.WideChar(Character);
    Event.unmodified_character := System.WideChar(Character);
  end;

var
  Current: NSEvent;
begin
  Current := NSApplication.sharedApplication.currentEvent;
  if (Current <> nil) and (Current.type_ = NSFlagsChanged) then
  begin
    Event.native_key_code := Current.keyCode;
    Exit;
  end;
  if (Current <> nil) and ((Current.type_ = NSKeyDown) or (Current.type_ = NSKeyUp)) then
  begin
    Event.native_key_code := Current.keyCode;
    if Current.characters.length > 0 then
      Event.character := System.WideChar(Current.characters.characterAtIndex(0));
    if Current.charactersIgnoringModifiers.length > 0 then
      Event.unmodified_character :=
        System.WideChar(Current.charactersIgnoringModifiers.characterAtIndex(0));
    Exit;
  end;
  { The numbers of Windows, and those of macOS with its characters }
  case Event.windows_key_code of
    $08: SetKey(kVK_Delete, $7F);
    $09: SetKey(kVK_Tab, 9);
    $0D: SetKey(kVK_Return, 13);
    $1B: SetKey(kVK_Escape, 27);
    $21: SetKey(kVK_PageUp, NSPageUpFunctionKey);
    $22: SetKey(kVK_PageDown, NSPageDownFunctionKey);
    $23: SetKey(kVK_End, NSEndFunctionKey);
    $24: SetKey(kVK_Home, NSHomeFunctionKey);
    $25: SetKey(kVK_LeftArrow, NSLeftArrowFunctionKey);
    $26: SetKey(kVK_UpArrow, NSUpArrowFunctionKey);
    $27: SetKey(kVK_RightArrow, NSRightArrowFunctionKey);
    $28: SetKey(kVK_DownArrow, NSDownArrowFunctionKey);
    $2E: SetKey(kVK_ForwardDelete, NSDeleteFunctionKey);
  end;
end;

procedure CefShowError(const Text: string);
var
  Title, Message: CFStringRef;
  Response: CFOptionFlags;
begin
  Title := CFStringCreateWithCString(nil, 'Error', kCFStringEncodingUTF8);
  Message := CFStringCreateWithCString(nil, PAnsiChar(Text), kCFStringEncodingUTF8);
  Response := 0;
  CFUserNotificationDisplayAlert(0, kCFUserNotificationStopAlertLevel, nil, nil, nil, Title,
    Message, nil, nil, nil, Response);
  if Message <> nil then
    CFRelease(Message);
  CFRelease(Title);
end;
{$endif}

{$ifdef LINUX}
{ A window of its own, because GTK may not have started. After ShowX11Message of CEF4Delphi. }
procedure CefShowError(const Text: string);
const
  LineHeight = 18;
  Margin = 20;
var
  Display: PXDisplay;
  Window: TXWindow;
  Event: TXEvent;
  DeleteWindow: TXAtom;
  Lines: TStringList;
  Screen, I, Width: Integer;
  Done: Boolean;
begin
  WriteLn(StdErr, Text);
  if not HasX11 then
    Exit;
  Display := X11.OpenDisplay(nil);
  if Display = nil then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    Width := 30;
    for I := 0 to Lines.Count - 1 do
      if Length(Lines[I]) > Width then
        Width := Length(Lines[I]);
    Screen := X11.DefaultScreen(Display);
    Window := X11.CreateSimpleWindow(Display, X11.RootWindow(Display, Screen), 100, 100,
      Width * 7 + 2 * Margin, Lines.Count * LineHeight + 2 * Margin, 1,
      X11.BlackPixel(Display, Screen), X11.WhitePixel(Display, Screen));
    X11.StoreName(Display, Window, 'Error');
    X11.SelectInput(Display, Window, ExposureMask or KeyPressMask);
    DeleteWindow := X11.InternAtom(Display, 'WM_DELETE_WINDOW', 0);
    X11.SetWMProtocols(Display, Window, @DeleteWindow, 1);
    X11.MapWindow(Display, Window);
    Done := False;
    while not Done do
    begin
      X11.NextEvent(Display, Event);
      case Event._type of
        Expose:
          for I := 0 to Lines.Count - 1 do
            X11.DrawString(Display, Window, X11.DefaultGC(Display, Screen), Margin,
              Margin + (I + 1) * LineHeight - 4, PAnsiChar(Lines[I]), Length(Lines[I]));
        KeyPress, ClientMessage:
          Done := True;
      end;
    end;
    X11.DestroyWindow(Display, Window);
  finally
    Lines.Free;
    X11.CloseDisplay(Display);
  end;
end;
{$endif}

{$if not defined(DARWIN) and not defined(LINUX)}
procedure CefShowError(const Text: string);
begin
end;
{$endif}

{$ifdef DARWIN}
type
  { What Chromium asks of the application object }
  CrAppProtocol = objcprotocol
    function isHandlingSendEvent: ObjCBOOL; message 'isHandlingSendEvent';
  end;

  CrAppControlProtocol = objcprotocol(CrAppProtocol)
    procedure setHandlingSendEvent(value: ObjCBOOL); message 'setHandlingSendEvent:';
  end;

  CefAppProtocol = objcprotocol(CrAppControlProtocol)
  end;

  { Never used itself. NSApplication gets its methods. }
  TArtiCefApplication = objcclass(NSApplication, CefAppProtocol)
    function isHandlingSendEvent: ObjCBOOL;
    procedure setHandlingSendEvent(value: ObjCBOOL);
  end;

  TSendEvent = procedure(Self: id; Command: SEL; Event: NSEvent); cdecl;

function class_addProtocol(Cls, Protocol: Pointer): ObjCBOOL; cdecl; external 'objc';
function class_addMethod(Cls: Pointer; Name: SEL; Code: Pointer; Types: PAnsiChar): ObjCBOOL;
  cdecl; external 'objc';
function class_getInstanceMethod(Cls: Pointer; Name: SEL): Pointer; cdecl; external 'objc';
function method_getImplementation(Method: Pointer): Pointer; cdecl; external 'objc';
function method_getTypeEncoding(Method: Pointer): PAnsiChar; cdecl; external 'objc';
function method_setImplementation(Method, Code: Pointer): Pointer; cdecl; external 'objc';
function objc_getProtocol(Name: PAnsiChar): Pointer; cdecl; external 'objc';

var
  HandlesEvent: Boolean = False;
  SendEventBefore: TSendEvent = nil;

function TArtiCefApplication.isHandlingSendEvent: ObjCBOOL;
begin
  Result := HandlesEvent;
end;

procedure TArtiCefApplication.setHandlingSendEvent(value: ObjCBOOL);
begin
  HandlesEvent := value;
end;

procedure SendEvent(Self: id; Command: SEL; Event: NSEvent); cdecl;
var
  Before: Boolean;
begin
  Before := HandlesEvent;
  HandlesEvent := True;
  try
    SendEventBefore(Self, Command, Event);
  finally
    HandlesEvent := Before;
  end;
end;

{ The class of the object stays as it is. macOS watches the application object, which gives it a
  class of its own, and the program would end when that one is replaced. }
procedure AddCrDelegate;
var
  Target, Source, Method: Pointer;

  procedure Add(Name: SEL);
  begin
    Method := class_getInstanceMethod(Source, Name);
    class_addMethod(Target, Name, method_getImplementation(Method),
      method_getTypeEncoding(Method));
  end;

begin
  if Assigned(SendEventBefore) then
    Exit;
  Target := Pointer(NSApplication.classClass);
  Source := Pointer(TArtiCefApplication.classClass);
  Add(objcselector('isHandlingSendEvent'));
  Add(objcselector('setHandlingSendEvent:'));
  class_addProtocol(Target, objc_getProtocol('CefAppProtocol'));
  Method := class_getInstanceMethod(Target, objcselector('sendEvent:'));
  { Known before the change, so that no event finds it missing }
  Pointer(SendEventBefore) := method_getImplementation(Method);
  method_setImplementation(Method, @SendEvent);
end;

type
  TSandboxStart = function(Count: Integer; Values: PPAnsiChar): Pointer; cdecl;
  TSandboxEnd = procedure(Context: Pointer); cdecl;

var
  SandboxContext: Pointer = nil;
  SandboxEnd: TSandboxEnd = nil;

function CefEnterSandbox: Boolean;
var
  Sandbox: TLibHandle;
  Start: TSandboxStart;
begin
  Result := False;
  { From Name.app/Contents/Frameworks/Name Helper.app/Contents/MacOS/Name Helper }
  Sandbox := LoadLibrary(ExpandFileName(ExtractFilePath(ParamStr(0)) +
    '../../../Chromium Embedded Framework.framework/Libraries/libcef_sandbox.dylib'));
  if Sandbox = NilHandle then
    Exit;
  Pointer(Start) := GetProcAddress(Sandbox, 'cef_sandbox_initialize');
  Pointer(SandboxEnd) := GetProcAddress(Sandbox, 'cef_sandbox_destroy');
  if (Start = nil) or (SandboxEnd = nil) then
    Exit;
  SandboxContext := Start(argc, argv);
  Result := SandboxContext <> nil;
end;

procedure CefLeaveSandbox;
begin
  if SandboxContext <> nil then
    SandboxEnd(SandboxContext);
  SandboxContext := nil;
end;
{$endif}

end.

unit uCEFWinControl;

{$I cef.inc}

{$IFDEF FPC}
  {$MODE OBJFPC}{$H+}
  {$IFDEF MACOSX}
    {$ModeSwitch objectivec1}
  {$ENDIF}
{$ENDIF}

{$IFNDEF TARGET_64BITS}{$ALIGN ON}{$ENDIF}
{$MINENUMSIZE 4}

interface

uses
  {$IFDEF DELPHI16_UP}
    {$IFDEF MSWINDOWS}WinApi.Windows, {$ENDIF} System.Classes, Vcl.Controls, Vcl.Graphics;
  {$ELSE}
    {$IFDEF MSWINDOWS}Windows,{$ENDIF} Classes, Vcl.Forms, Vcl.Controls, Vcl.Graphics
    {$IFDEF FPC}
      {$IF DEFINED(LCLQT) OR DEFINED(LCLQT5) OR DEFINED(LCLQT6) OR DEFINED(LCLGTK3)}, ExtCtrls{$IFEND}
      , uCEFTypes, uCEFArtiVcl {$IFDEF LINUX}, uCEFArti{$ENDIF} {$IFDEF MACOSX}, CocoaAll{$ENDIF}
    {$ENDIF}
    ;
  {$ENDIF}

type
  /// <summary>
  /// Custom TWinControl used by CEF browsers.
  /// </summary>
  TCEFWinControl = class({$IF DEFINED(LCLQT) OR DEFINED(LCLQT5) OR DEFINED(LCLQT6) OR DEFINED(LCLGTK3)}TCustomPanel{$ELSE}TWinControl{$IFEND})
    protected
      function  GetChildWindowHandle : TCefWindowHandle; virtual;
      procedure Resize; override;
      {$IFDEF LINUX}
      // Added for Arti Studio: Chromium has an X11 window of its own, and GTK does not know who should have the keys.
      procedure DoEnter; override;
      procedure DoExit; override;
      procedure KeysArrived(Data : PtrInt);
      procedure GiveKeysToBrowser; virtual;
      {$ENDIF}

    public
      {$IFDEF LINUX}
      destructor  Destroy; override;
      {$ENDIF}
      /// <summary>
      /// Take a snapshot of the browser contents into aBitmap. This function only works in Windows without hardware acceleration.
      /// </summary>
      function    TakeSnapshot(var aBitmap : TBitmap) : boolean;
      /// <summary>
      /// Destroy the child windows created by the browser.
      /// </summary>
      function    DestroyChildWindow : boolean;
      /// <summary>
      /// Exposes the CreateHandle procedure to create the Handle at any time.
      /// </summary>
      procedure   CreateHandle; // Changed for Arti Studio: not virtual. CreateWidget is.
      /// <summary>
      /// Invalidate the child windows created by the browser.
      /// </summary>
      procedure   InvalidateChildren;
      /// <summary>
      /// Updates the size of the child windows created by the browser.
      /// </summary>
      procedure   UpdateSize; virtual;
      {$IF DEFINED(LCLQT) OR DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
      /// <summary>
      /// Set this widget as native with a native window handle.
      /// </summary>
      procedure   SetQTWidgetAsNative;
      {$IFEND}
      /// <summary>
      /// Handle of the first child window created by the browser.
      /// </summary>
      property  ChildWindowHandle : TCefWindowHandle  read GetChildWindowHandle;

    published
      property  Align;
      property  Anchors;
      property  Color;
      property  Constraints;
      property  TabStop;
      property  TabOrder;
      property  Visible;
      property  Enabled;
      property  ShowHint;
      property  Hint;
      property  OnResize;        
      property  OnEnter;
      property  OnExit;
      {$IFNDEF FPC}
      property  OnCanResize;
      {$ENDIF}
      {$IFDEF DELPHI14_UP}
      property  Touch;
      property  OnGesture;
      {$ENDIF}
      {$IFDEF DELPHI12_UP}
      property  ParentDoubleBuffered;
      {$ENDIF}
  end;

implementation

{$IFDEF LCLQT}uses qtwidgets, qt4;{$ENDIF}
{$IFDEF LCLQT5}uses qtwidgets, qt5;{$ENDIF}
{$IFDEF LCLQT6}uses qtwidgets, qt6;{$ENDIF}

function TCEFWinControl.GetChildWindowHandle : TCefWindowHandle;
begin
  {$IFDEF MSWINDOWS}
  if not(csDesigning in ComponentState) and HandleAllocated then
    Result := GetWindow(Handle, GW_CHILD)
   else
  {$ENDIF}
    Result := 0;
end;

procedure TCEFWinControl.CreateHandle;
begin
  HandleNeeded;
end;

{$IF DEFINED(LCLQT) OR DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
procedure TCEFWinControl.SetQTWidgetAsNative;
begin
  TQtWidget(Handle).setAttribute(QtWA_NativeWindow); // This widget becomes native...
  TQtWidget(Handle).setAttribute(QtWA_DontCreateNativeAncestors); // ...but not the ancestors.
end;
{$IFEND}

procedure TCEFWinControl.InvalidateChildren;
begin
  if HandleAllocated then
    Invalidate; // Changed for Arti Studio
end;

procedure TCEFWinControl.UpdateSize;
{$IFDEF MSWINDOWS}
var
  TempRect : TRect;
  TempHWND : THandle;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  TempHWND := ChildWindowHandle;
  if (TempHWND = 0) then exit;

  TempRect := GetClientRect;

  SetWindowPos(TempHWND, 0,
               0, 0, TempRect.right, TempRect.bottom,
               SWP_NOZORDER);
  {$ENDIF}
end;

function TCEFWinControl.TakeSnapshot(var aBitmap : TBitmap) : boolean;
{$IFDEF MSWINDOWS}
var
  TempHWND   : HWND;
  TempDC     : HDC;
  TempRect   : TRect;
  TempWidth  : Integer;
  TempHeight : Integer;
{$ENDIF}
begin
  Result := False;
  {$IFDEF MSWINDOWS}

  TempHWND := ChildWindowHandle;
  if (TempHWND = 0) then exit;
  {$IFDEF DELPHI16_UP}Winapi.{$ENDIF}Windows.GetClientRect(TempHWND, TempRect);
  TempDC     := GetDC(TempHWND);
  TempWidth  := TempRect.Right  - TempRect.Left;
  TempHeight := TempRect.Bottom - TempRect.Top;

  if (aBitmap = nil) then
    aBitmap := TBitmap.Create;

  aBitmap.Height := TempHeight;
  aBitmap.Width  := TempWidth;

  Result := BitBlt(aBitmap.Canvas.Handle, 0, 0, TempWidth, TempHeight,
                   TempDC, 0, 0, SRCCOPY);

  ReleaseDC(TempHWND, TempDC);
  {$ENDIF}
end;

function TCEFWinControl.DestroyChildWindow : boolean;
{$IFDEF MSWINDOWS}
var
  TempHWND : HWND;
{$ENDIF}
{$IFDEF FPC}{$IFDEF MACOSX}
var
  ViewObj: NSObject;
{$ENDIF}{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  TempHWND := ChildWindowHandle;
  Result   := (TempHWND <> 0) and DestroyWindow(TempHWND);
  {$ELSE}
  Result := False;
  {$IFDEF FPC}{$IFDEF MACOSX}
  ViewObj := NSObject(ChildWindowHandle);
  if ViewObj <> nil then begin
    if ViewObj.isKindOfClass_(nsview) then begin
      NSView(ViewObj).removeFromSuperview;
      Result := True;
    end;
  end;
  {$ENDIF}{$ENDIF}
  {$ENDIF}
end;

{$IFDEF LINUX}
procedure KeysCame(Data : Pointer);
begin
  // GTK is still at work on the event.
  Application.QueueAsyncCall(@TCEFWinControl(Data).KeysArrived, 0);
end;

destructor TCEFWinControl.Destroy;
begin
  CefUnwatchKeys(self);
  Application.RemoveAsyncCalls(self);
  inherited Destroy;
end;

procedure TCEFWinControl.KeysArrived(Data : PtrInt);
begin
  if Focused and HandleAllocated and CefMissesKeys(Handle) then GiveKeysToBrowser;
end;

procedure TCEFWinControl.GiveKeysToBrowser;
begin
  // Only the descendants know the browser.
end;

procedure TCEFWinControl.DoEnter;
begin
  inherited DoEnter;

  if not(csDesigning in ComponentState) then
    begin
      CefWatchKeys(Handle, @KeysCame, self);
      Application.QueueAsyncCall(@KeysArrived, 0);
    end;
end;

procedure TCEFWinControl.DoExit;
begin
  if not(csDesigning in ComponentState) and HandleAllocated then
    CefTakeKeysBack(Handle);
  inherited DoExit;
end;
{$ENDIF}

procedure TCEFWinControl.Resize;
begin
  inherited Resize;

  UpdateSize;
end;

end.

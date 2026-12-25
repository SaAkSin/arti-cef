{ What the IDE of Arti Studio needs for CEF4Delphi: the pages of the palette and the pictures.
  Programs do not use this unit, because DesignIntf only exists in the IDE. It takes the place of
  the Register procedures that the units have for Lazarus.

  This file is part of the package of CEF4Delphi for Arti Studio, and has the same license as
  CEF4Delphi. See LICENSE.md. }
unit CefArtiReg;

interface

procedure Register;

implementation

{$R chromium.dcr}

uses
  Classes, DesignIntf, uCEFChromium, uCEFWindowParent, uCEFChromiumWindow, uCEFBufferPanel,
  uCEFWorkScheduler, uCEFServerComponent, uCEFLinkedWindowParent, uCEFUrlRequestClientComponent,
  uCEFSentinel, uCEFBrowserWindow, uCEFOsrBrowserWindow, uCEFBrowserViewComponent,
  uCEFLabelButtonComponent, uCEFMenuButtonComponent, uCEFPanelComponent, uCEFTextfieldComponent,
  uCEFScrollViewComponent, uCEFWindowComponent;

procedure Register;
begin
  RegisterComponents('Chromium', [TChromium, TCEFWindowParent, TChromiumWindow, TBufferPanel,
    TCEFWorkScheduler, TCEFServerComponent, TCEFLinkedWindowParent, TCEFUrlRequestClientComponent,
    TCEFSentinel, TBrowserWindow, TOsrBrowserWindow]);
  RegisterComponents('Chromium Views Framework', [TCEFBrowserViewComponent,
    TCEFLabelButtonComponent, TCEFMenuButtonComponent, TCEFPanelComponent, TCEFTextfieldComponent,
    TCEFScrollViewComponent, TCEFWindowComponent]);
  { They are parts of TBrowserWindow and TOsrBrowserWindow, which use these events themselves. }
  RegisterClasses([TEmbeddedChromium, TEmbeddedOsrChromium]);
  UnlistPublishedProperty(TEmbeddedChromium, 'OnClose');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnPaint');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnGetViewRect');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnCursorChange');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnGetScreenPoint');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnGetScreenInfo');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnPopupShow');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnPopupSize');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnTooltip');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnBeforePopup');
  UnlistPublishedProperty(TEmbeddedOsrChromium, 'OnIMECompositionRangeChanged');
end;

end.

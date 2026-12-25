{ The program that Chromium starts for its own processes: one draws the pages, one talks to the
  graphics card, and so on. scripts/cef.sh puts it next to a program on Linux, and five copies of it
  into the bundle on macOS. A program with the VCL cannot do this work itself on Linux: GTK has
  started threads by the time the program begins, and Chromium cannot use such a process.

  A program with schemes or with handlers for the renderer of its own needs its own helper, in which
  GlobalCEFApp gets the same OnRegCustomSchemes and the events for the renderer. }
program CefHelper;

{$mode delphi}{$H+}

uses
  {$ifdef DARWIN}SysUtils, uCEFArti,{$endif} uCEFApplicationCore;

begin
  {$ifdef DARWIN}
  { The program says --no-sandbox when GlobalCEFApp.NoSandbox is True. }
  if not FindCmdLineSwitch('-no-sandbox') and not CefEnterSandbox then
    Halt(2);
  {$endif}
  GlobalCEFApp := TCefApplicationCore.Create;
  { Chromium starts many of these, and starts them again. The user must not see a window for each. }
  GlobalCEFApp.ShowMessageDlg := False;
  {$ifdef DARWIN}
  GlobalCEFApp.InitLibLocationFromArgs;
  { From Name.app/Contents/Frameworks/Name Helper.app/Contents/MacOS/Name Helper }
  if GlobalCEFApp.FrameworkDirPath = '' then
    GlobalCEFApp.FrameworkDirPath := UTF8Decode(ExpandFileName(ExtractFilePath(ParamStr(0)) +
      '../../../Chromium Embedded Framework.framework'));
  {$endif}
  GlobalCEFApp.StartSubProcess;
  DestroyGlobalCEFApp;
  {$ifdef DARWIN}
  CefLeaveSandbox;
  {$endif}
end.

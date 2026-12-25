{ Starts and stops Chromium. A program with a browser can take this unit as it is. }
unit CefStart;

interface

{ Returns False when Chromium cannot run. The user has seen why then. TOsrBrowserWindow, which
  paints the page itself, needs OffScreen. With Quiet there is no window for an error. }
function StartCef(OffScreen: Boolean = False; Quiet: Boolean = False): Boolean;
procedure StopCef;

implementation

uses
  SysUtils, uCEFArti, uCEFApplication, uCEFWorkScheduler;

procedure WorkIsWaiting(const Delay: Int64);
begin
  { Any thread }
  if GlobalCEFWorkScheduler <> nil then
    GlobalCEFWorkScheduler.ScheduleMessagePumpWork(Delay);
end;

function StartCef(OffScreen, Quiet: Boolean): Boolean;
begin
  {$ifdef DARWIN}
  AddCrDelegate;
  {$endif}
  { The event loop of the VCL stays in charge, and gives Chromium its turns. }
  GlobalCEFWorkScheduler := TCEFWorkScheduler.Create(nil);
  GlobalCEFApp := TCefApplication.Create;
  GlobalCEFApp.ShowMessageDlg := not Quiet;
  GlobalCEFApp.ExternalMessagePump := True;
  GlobalCEFApp.MultiThreadedMessageLoop := False;
  GlobalCEFApp.OnScheduleMessagePumpWork := WorkIsWaiting;
  GlobalCEFApp.WindowlessRenderingEnabled := OffScreen;
  { Cookies and the like are kept here. Two programs cannot share a folder. }
  GlobalCEFApp.RootCache := UTF8Decode(IncludeTrailingPathDelimiter(GetAppConfigDir(False)) +
    'cef');
  GlobalCEFApp.Cache := GlobalCEFApp.RootCache;
  {$ifdef DARWIN}
  { The helpers run in the sandbox of Chromium. }
  GlobalCEFApp.NoSandbox := False;
  { Otherwise macOS asks the user for the password of the keychain. Cookies are not encrypted. }
  GlobalCEFApp.UseMockKeyChain := True;
  {$else}
  { What scripts/cef.sh has put next to the program }
  GlobalCEFApp.FrameworkDirPath := UTF8Decode(ExtractFileDir(ParamStr(0)));
  GlobalCEFApp.ResourcesDirPath := GlobalCEFApp.FrameworkDirPath;
  GlobalCEFApp.LocalesDirPath := UTF8Decode(ExtractFilePath(ParamStr(0)) + 'locales');
  GlobalCEFApp.BrowserSubprocessPath := UTF8Decode(ExtractFilePath(ParamStr(0)) + 'CefHelper');
  {$endif}
  Result := GlobalCEFApp.StartMainProcess;
end;

procedure StopCef;
begin
  { The forms have to be gone before. }
  if GlobalCEFWorkScheduler <> nil then
    GlobalCEFWorkScheduler.StopScheduler;
  DestroyGlobalCEFApp;
  DestroyGlobalCEFWorkScheduler;
end;

end.

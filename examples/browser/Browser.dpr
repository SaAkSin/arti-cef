{ A small browser with CEF4Delphi for Arti Studio. README.md tells how to build and run it. }
program Browser;

uses
  Vcl.Forms,
  CefStart in 'CefStart.pas',
  MainUnit in 'MainUnit.pas' {MainForm};

begin
  if StartCef then
  begin
    Application.Initialize;
    Application.Title := 'Browser';
    Application.CreateForm(TMainForm, MainForm);
    Application.Run;
  end;
  StopCef;
end.

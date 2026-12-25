unit MainUnit;

interface

uses
  SysUtils, Classes, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls, uCEFTypes,
  uCEFInterfaces, uCEFBrowserWindow, uCEFLinkedWinControlBase, uCEFWinControl;

type
  TMainForm = class(TForm)
    TopPanel: TPanel;
    BackButton: TButton;
    ForwardButton: TButton;
    ReloadButton: TButton;
    AddressEdit: TEdit;
    Web: TBrowserWindow;
    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure BackButtonClick(Sender: TObject);
    procedure ForwardButtonClick(Sender: TObject);
    procedure ReloadButtonClick(Sender: TObject);
    procedure AddressEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure WebBrowserClosed(Sender: TObject);
  private
    procedure AddressChange(Sender: TObject; const Browser: ICefBrowser; const Frame: ICefFrame;
      const Url: ustring);
    procedure TitleChange(Sender: TObject; const Browser: ICefBrowser; const Title: ustring);
    procedure StateChange(Sender: TObject; const Browser: ICefBrowser;
      IsLoading, CanGoBack, CanGoForward: Boolean);
    procedure BeforePopup(Sender: TObject; const Browser: ICefBrowser; const Frame: ICefFrame;
      Popup_id: Integer; const TargetUrl, TargetFrameName: ustring;
      TargetDisposition: TCefWindowOpenDisposition; UserGesture: Boolean;
      const PopupFeatures: TCefPopupFeatures; var WindowInfo: TCefWindowInfo;
      var Client: ICefClient; var Settings: TCefBrowserSettings;
      var Extra_info: ICefDictionaryValue; var NoJavascriptAccess: Boolean; var Result: Boolean);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.dfm}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  Web.Chromium.OnAddressChange := AddressChange;
  Web.Chromium.OnTitleChange := TitleChange;
  Web.Chromium.OnLoadingStateChange := StateChange;
  Web.Chromium.OnBeforePopup := BeforePopup;
  if ParamCount > 0 then
    AddressEdit.Text := ParamStr(1);
  Web.LoadURL(UTF8Decode(AddressEdit.Text));
end;

{ Chromium closes the browser in its own time. The form waits for that. }
procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := Web.IsClosed;
  if not CanClose then
    Web.CloseBrowser(True);
end;

procedure TMainForm.WebBrowserClosed(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.BackButtonClick(Sender: TObject);
begin
  Web.Chromium.GoBack;
end;

procedure TMainForm.ForwardButtonClick(Sender: TObject);
begin
  Web.Chromium.GoForward;
end;

procedure TMainForm.ReloadButtonClick(Sender: TObject);
begin
  Web.Chromium.Reload;
end;

procedure TMainForm.AddressEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then
    Exit;
  Key := 0;
  Web.LoadURL(UTF8Decode(AddressEdit.Text));
end;

{ With the event loop of the VCL in charge, the events of Chromium come in the main thread. }

procedure TMainForm.AddressChange(Sender: TObject; const Browser: ICefBrowser;
  const Frame: ICefFrame; const Url: ustring);
begin
  if Frame.IsMain then
    AddressEdit.Text := UTF8Encode(Url);
end;

procedure TMainForm.TitleChange(Sender: TObject; const Browser: ICefBrowser;
  const Title: ustring);
begin
  Caption := UTF8Encode(Title);
end;

procedure TMainForm.StateChange(Sender: TObject; const Browser: ICefBrowser;
  IsLoading, CanGoBack, CanGoForward: Boolean);
begin
  BackButton.Enabled := CanGoBack;
  ForwardButton.Enabled := CanGoForward;
end;

{ What wants a window of its own opens here. }
procedure TMainForm.BeforePopup(Sender: TObject; const Browser: ICefBrowser;
  const Frame: ICefFrame; Popup_id: Integer; const TargetUrl, TargetFrameName: ustring;
  TargetDisposition: TCefWindowOpenDisposition; UserGesture: Boolean;
  const PopupFeatures: TCefPopupFeatures; var WindowInfo: TCefWindowInfo;
  var Client: ICefClient; var Settings: TCefBrowserSettings;
  var Extra_info: ICefDictionaryValue; var NoJavascriptAccess: Boolean; var Result: Boolean);
begin
  Result := True;
  if UserGesture then
    Web.LoadURL(TargetUrl);
end;

end.

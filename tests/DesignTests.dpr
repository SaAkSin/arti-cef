{ What the IDE of Arti Studio makes of the package. It is given the .dpk. }
program DesignTests;

{$APPTYPE CONSOLE}

uses
  SysUtils, Classes, TypInfo, DesignIntf, DesignEditors, Ide.Components, Ide.Packages,
  uCEFChromium, uCEFBrowserWindow, CefArtiReg;

type
  TReader = class
    Names: string;
    procedure AddProperty(const Prop: IProperty);
  end;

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

procedure TReader.AddProperty(const Prop: IProperty);
begin
  Names := Names + Prop.GetName + ' ';
end;

procedure TestPackage(const FileName: string);
var
  List: TPackageList;
  Item: TPackage;
begin
  List := TPackageList.Create;
  try
    Item := List.Add(FileName);
    Check('no error: ' + Item.Error, Item.Error = '');
    Check('nothing missing: ' + Item.Missing.CommaText, Item.Missing.Count = 0);
    Check('unit with Register: ' + Item.RegisterUnits.CommaText,
      SameText(Item.RegisterUnits.CommaText, 'CefArtiReg'));
    Check('pictures', Item.Icons.Count = 1);
  finally
    List.Free;
  end;
end;

function CountOf(const Page: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(PaletteItems) do
    if PaletteItems[I].Page = Page then
      Inc(Result);
end;

procedure TestPalette;
begin
  RegisterUnit('CefArtiReg', Register);
  Check('no errors: ' + RegisterErrors, RegisterErrors = '');
  Check('components: ' + IntToStr(CountOf('Chromium')), CountOf('Chromium') = 11);
  Check('views: ' + IntToStr(CountOf('Chromium Views Framework')),
    CountOf('Chromium Views Framework') = 7);
  Check('unit of TChromium', UnitOfClass(TChromium) = 'uCEFChromium');
end;

function EventsOf(Component: TComponent): string;
var
  Selection: IDesignerSelections;
  Reader: TReader;
begin
  Reader := TReader.Create;
  try
    Selection := CreateSelectionList;
    Selection.Add(Component);
    GetComponentProperties(Selection, [tkMethod], nil, Reader.AddProperty);
    Result := ' ' + Reader.Names;
  finally
    Selection := nil;
    Reader.Free;
  end;
end;

procedure TestEvents;
var
  Plain: TChromium;
  Web: TBrowserWindow;
begin
  Plain := TChromium.Create(nil);
  Web := TBrowserWindow.Create(nil);
  try
    Check('OnClose of TChromium', Pos(' OnClose ', EventsOf(Plain)) > 0);
    Check('TBrowserWindow keeps OnClose for itself',
      Pos(' OnClose ', EventsOf(Web.Chromium)) = 0);
    Check('and shows the others', Pos(' OnTitleChange ', EventsOf(Web.Chromium)) > 0);
  finally
    Web.Free;
    Plain.Free;
  end;
end;

begin
  TestPackage(ParamStr(1));
  TestPalette;
  TestEvents;
  if Failed > 0 then
  begin
    WriteLn(Failed, ' failed');
    Halt(1);
  end;
  WriteLn('All tests of the package for the IDE passed');
end.

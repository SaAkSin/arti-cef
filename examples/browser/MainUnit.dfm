object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'Browser'
  ClientHeight = 640
  ClientWidth = 960
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  TextHeight = 15
  object TopPanel: TPanel
    Left = 0
    Top = 0
    Width = 960
    Height = 41
    Align = alTop
    BevelOuter = bvNone
    ShowCaption = False
    TabOrder = 0
    object BackButton: TButton
      Left = 8
      Top = 8
      Width = 40
      Height = 25
      Caption = #9664
      Enabled = False
      TabOrder = 0
      OnClick = BackButtonClick
    end
    object ForwardButton: TButton
      Left = 52
      Top = 8
      Width = 40
      Height = 25
      Caption = #9654
      Enabled = False
      TabOrder = 1
      OnClick = ForwardButtonClick
    end
    object ReloadButton: TButton
      Left = 96
      Top = 8
      Width = 72
      Height = 25
      Caption = #49352#47196' '#44256#52840
      TabOrder = 2
      OnClick = ReloadButtonClick
    end
    object AddressEdit: TEdit
      Left = 176
      Top = 9
      Width = 776
      Height = 23
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 3
      Text = 'https://www.freepascal.org/'
      OnKeyDown = AddressEditKeyDown
    end
  end
  object Web: TBrowserWindow
    Left = 0
    Top = 41
    Width = 960
    Height = 599
    Align = alClient
    TabOrder = 1
    OnBrowserClosed = WebBrowserClosed
  end
end

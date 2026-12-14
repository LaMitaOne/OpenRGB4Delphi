{----------------------------------------------------------------------------*\
| OpenRGBShowcase.dpr - project file for the OpenRGB4Delphi FMX showcase.     |
|                                                                             |
| Target: Delphi 11 Alexandria / 12 Athens / 13 Florence, Win32 or Win64,     |
| FMX (FireMonkey). Open this file in the IDE and press F9.                   |
|                                                                             |
| If OpenRGB.Client.pas lives somewhere else relative to this file, adjust    |
| the path in the uses clause below.                                          |
\*----------------------------------------------------------------------------}
program OpenRGBShowcase;

uses
  FMX.Forms,
  OpenRGB.Client in '..\OpenRGB.Client.pas',
  uMainForm in 'uMainForm.pas' {MainForm};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.

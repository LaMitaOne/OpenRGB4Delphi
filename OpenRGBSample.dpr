{----------------------------------------------------------------------------*\
| OpenRGBSample - small FMX demo for the OpenRGB.Client unit.                 |
|                                                                             |
| Build with RAD Studio Delphi 11/12/13 (open OpenRGBSample.dproj, or the     |
| .dpr directly) for Win64 and press F9.                                      |
|                                                                             |
| SPDX-License-Identifier: MIT                                                |
\*----------------------------------------------------------------------------}
program OpenRGBSample;

uses
  System.StartUpCopy,
  FMX.Forms,
  OpenRGB.Client in '..\OpenRGB.Client.pas',
  uMainForm in 'uMainForm.pas' {MainForm};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.

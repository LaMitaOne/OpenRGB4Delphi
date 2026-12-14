{----------------------------------------------------------------------------*\
| uMainForm - FMX showcase for OpenRGB4Delphi (uses OpenRGB.Client).          |
|                                                                             |
| What this sample demonstrates:                                             |
|   - Connecting to an OpenRGB SDK server and negotiating the protocol        |
|     version (status line shows the active protocol version).               |
|   - Device inspector: all controllers with type and LED count, the zones   |
|     of the selected device and its native hardware modes, including        |
|     switching a hardware mode via ActivateMode (UPDATEMODE).               |
|   - A live LED preview drawn with a TPaintBox: every LED is a glowing      |
|     cell. Click & drag paints the selected color onto single LEDs          |
|     (SetSingleLED) - a mini pixel editor for your LED strip.               |
|   - A 60 FPS effect engine that computes every LED individually and        |
|     streams the result with SetDeviceColors (UPDATELEDS) or, when a zone   |
|     is selected, SetZoneColors (UPDATEZONELEDS):                           |
|       * Solid Color            (TColorPanel with live update while dragging)|
|       * Single LED Paint       (interactive painting buffer)               |
|       * Rainbow Wave           (soft running rainbow, speed slider)        |
|       * Knight Rider Scanner   (K.I.T.T. sweep with fading tail; the       |
|                                 scanner color is the paint color picker)   |
|       * Plasma / Cyberpunk Pulse (two-color sinus gradient)                |
|       * Simulated Audio Spectrum (decaying VU bars, visualizer demo)       |
|       * Desktop Ambilight      (GDI screen capture: the primary monitor    |
|                                 is StretchBlt-ed into a 64x36 top-down     |
|                                 DIB Section with direct RAM access; 1D     |
|                                 strips map across the screen width, 2D     |
|                                 matrix zones mirror the desktop            |
|                                 cell-by-cell, all with soft smoothing)     |
|   - FPS and packets-per-second readout to show the TCP stream cadence.     |
|                                                                             |
| Testing without hardware:                                                  |
|   Start OpenRGB, enable the SDK server (Settings -> SDK Server, port       |
|   6742) and add an E1.31 virtual device (Settings -> E1.31). The virtual   |
|   controller behaves like a real LED strip and can drive the full sample.  |
|                                                                             |
| All OpenRGB calls are synchronous and run on the UI thread; the client's   |
| TimeoutMs keeps the UI responsive if the server stops answering.           |
|                                                                             |
| SPDX-License-Identifier: MIT                                               |
\*----------------------------------------------------------------------------}
unit uMainForm;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Classes,
  System.Math,
  System.Diagnostics,
  FMX.Types,
  FMX.Controls,
  FMX.Forms,
  FMX.Graphics,
  FMX.Dialogs,
  FMX.StdCtrls,
  FMX.Edit,
  FMX.ListBox,
  FMX.Colors,
  FMX.Objects,
  FMX.Controls.Presentation,
  OpenRGB.Client, FMX.Layouts;

type
  { Live effect rendered by the 60 FPS engine. Order matches cbbEffect. }
  TEffectKind = (
    ekSolid,      // one static color on every LED
    ekPaint,      // interactive per-LED painting
    ekRainbow,    // running rainbow wave
    ekKitt,       // Knight Rider scanner
    ekPlasma,     // two-color sinus plasma
    ekSpectrum,   // simulated audio bars
    ekAmbilight); // Desktop Ambilight (live screen capture)

  TMainForm = class(TForm)
    lblHost: TLabel;
    edtHost: TEdit;
    lblPort: TLabel;
    edtPort: TEdit;
    btnConnect: TButton;
    btnRefresh: TButton;
    btnCustomMode: TButton;
    lblDevices: TLabel;
    lstDevices: TListBox;
    lblZones: TLabel;
    lstZones: TListBox;
    lblModes: TLabel;
    cbbMode: TComboBox;
    btnActivateMode: TButton;
    lblModeInfo: TLabel;
    lblPreview: TLabel;
    pbLeds: TPaintBox;
    lblHint: TLabel;
    lblEffect: TLabel;
    cbbEffect: TComboBox;
    lblSpeed: TLabel;
    trkSpeed: TTrackBar;
    lblPaint: TLabel;
    cbbPaint: TComboColorBox;
    btnClearPaint: TButton;
    lblSolid: TLabel;
    pnlSolid: TColorPanel;
    btnStream: TButton;
    chkAutoCustomMode: TCheckBox;
    lblFps: TLabel;
    lblStatus: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
    procedure btnRefreshClick(Sender: TObject);
    procedure btnCustomModeClick(Sender: TObject);
    procedure lstDevicesClick(Sender: TObject);
    procedure lstZonesClick(Sender: TObject);
    procedure btnActivateModeClick(Sender: TObject);
    procedure cbbEffectChange(Sender: TObject);
    procedure btnClearPaintClick(Sender: TObject);
    procedure cbbPaintChange(Sender: TObject);
    procedure pnlSolidChange(Sender: TObject);
    procedure btnStreamClick(Sender: TObject);
    procedure edtPortKeyDown(Sender: TObject; var Key: Word;
      var KeyChar: Char; Shift: TShiftState);
    procedure pbLedsPaint(Sender: TObject; ACanvas: TCanvas);
    procedure pbLedsMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure pbLedsMouseMove(Sender: TObject; Shift: TShiftState;
      X, Y: Single);
    procedure pbLedsMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Single);
    procedure pbLedsMouseLeave(Sender: TObject);
  private
    FClient: TOpenRGBClient;
    FBusy: Boolean;
    { The 60 FPS engine timer is created in code so the .fmx stays simple. }
    FEffectTimer: TTimer;
    FStreaming: Boolean;
    FInTick: Boolean;

    FEffect: TEffectKind;
    FPhase: Double;                     // animation phase, scaled by the speed slider
    FViewZoneIndex: Integer;            // -1 = whole device, else zone index
    FViewLedCount: Integer;             // LED count of the current view
    FDisplayColors: TArray<TOpenRGBColor>;  // what the preview currently draws
    FPaintedColors: TArray<TOpenRGBColor>;  // persistent buffer for paint mode
    FPaintColor: TOpenRGBColor;
    FSolidColor: TOpenRGBColor;
    FSpecLevels: TArray<Single>;        // audio simulation bar levels
    FCells: TArray<TRectF>;             // LED rects for drawing and hit testing
    FPainting: Boolean;
    FLastPaintedCell: Integer;

    FSolidWatch: TStopwatch;            // throttles pushes while dragging the color
    FFpsWatch: TStopwatch;
    FFrames: Integer;
    FPacketsBase: Int64;

    { Desktop Ambilight state: a small 64x36 top-down DIB Section that gives
      direct RAM access to the downscaled screen image (no GetPixel), plus
      the previous frame used for soft color transitions. }
    FAmbilightDC: HDC;
    FAmbilightBitmap: HBITMAP;
    FAmbilightBits: PRGBQuad;               // 64 x 36 pixels, top-down
    FAmbilightPrev: TArray<TOpenRGBColor>;  // last blended frame

    function SelectedDevice: TOpenRGBDevice;
    procedure SetStatus(const AText: string);
    procedure UpdateButtons;
    procedure ClearInspector;
    procedure FillDeviceList;
    procedure SelectDevice(AIndex: Integer);
    procedure FillZoneList(const ADevice: TOpenRGBDevice);
    procedure FillModeList(const ADevice: TOpenRGBDevice);
    procedure InitViewBuffers(const ADevice: TOpenRGBDevice);
    function StartStreaming: Boolean;
    procedure StopStreaming(const AReason: string);
    procedure SendColors(const AColors: array of TOpenRGBColor);
    procedure ComputeFrame(var AColors: TArray<TOpenRGBColor>);
    procedure EffectTimerTick(Sender: TObject);
    procedure UpdateFpsLabel(AElapsedMs: Int64);
    function AbsoluteLedIndex(ALocalIndex: Integer): Integer;
    procedure PaintLed(ALocalIndex: Integer);
    procedure BuildCells;
    function HitTestLed(X, Y: Single): Integer;
    procedure CreateAmbilightSurface;
    procedure DestroyAmbilightSurface;
    procedure CaptureScreen;
    function AverageRegion(AX, AY, ASpanX, ASpanY: Integer): TOpenRGBColor;
    procedure ComputeAmbilightFrame(var AColors: TArray<TOpenRGBColor>);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.fmx}

const
  { Preview palette: a dark backdrop so glowing LED cells pop on any style. }
  PreviewBackground: TAlphaColor = $FF14141E;
  PreviewCellShadow: TAlphaColor = $FF0B0B12;
  PreviewGlow: TAlphaColor = $FFFFFFFF;
  PreviewText: TAlphaColor = $FF9AA3B5;
  { Desktop Ambilight capture buffer: a 16:9 mini screenshot in RAM. }
  AmbilightWidth = 64;
  AmbilightHeight = 36;

{--------------------------------------------------------------------------*\
 | Color helpers (HSV for the rainbow/VU effects, blending for plasma).     |
\*--------------------------------------------------------------------------}

function Clamp01(const AValue: Single): Single;
begin
  Result := Max(0.0, Min(1.0, AValue));
end;

function HSVToColor(AHue, ASat, AVal: Single): TOpenRGBColor;
var
  Sector: Integer;
  FracPart, C, X, M: Single;
  R, G, B: Single;
begin
  { Classic HSV to RGB conversion; the hue wraps around 360 degrees. }
  AHue := FMod(FMod(AHue, 360) + 360, 360);
  Sector := Trunc(AHue / 60) mod 6;
  FracPart := (AHue / 60) - Sector;
  C := AVal * ASat;
  X := C * (1 - Abs(FracPart * 2 - 1));
  M := AVal - C;
  case Sector of
    0: begin R := C; G := X; B := 0; end;
    1: begin R := X; G := C; B := 0; end;
    2: begin R := 0; G := C; B := X; end;
    3: begin R := 0; G := X; B := C; end;
    4: begin R := X; G := 0; B := C; end;
  else
    begin R := C; G := 0; B := X; end;
  end;
  Result := TOpenRGBColor.Create(Round((R + M) * 255), Round((G + M) * 255),
    Round((B + M) * 255));
end;

function BlendColors(const A, B: TOpenRGBColor; AT: Single): TOpenRGBColor;
begin
  AT := Clamp01(AT);
  Result := TOpenRGBColor.Create(Round(A.R + (B.R - A.R) * AT),
    Round(A.G + (B.G - A.G) * AT), Round(A.B + (B.B - A.B) * AT));
end;

function TrianglePhase(APhase: Double): Double;
{ Maps the phase to a 0..1..0 triangle wave; one sweep out and back = 1.0. }
var
  T: Double;
begin
  T := FMod(APhase, 2.0);
  if T > 1.0 then
    T := 2.0 - T;
  Result := T;
end;

function BarCount(ALedCount: Integer): Integer;
begin
  Result := Max(1, Min(12, ALedCount));
end;

{--------------------------------------------------------------------------*\
 | Lifecycle                                                                |
\*--------------------------------------------------------------------------}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FClient := TOpenRGBClient.Create(nil);
  FClient.ClientName := 'OpenRGB4Delphi FMX Showcase';
  FClient.TimeoutMs := 3000;

  FSolidColor := TOpenRGBColor.Create(255, 24, 96);
  FPaintColor := TOpenRGBColor.Create(255, 40, 40);
  cbbPaint.Color := FPaintColor.ToAlphaColor;
  pnlSolid.Color := FSolidColor.ToAlphaColor;
  FSolidWatch := TStopwatch.StartNew;

  FViewZoneIndex := -1;
  FViewLedCount := 0;
  FLastPaintedCell := -1;

  { Effect modes (TEffectKind order). }
  cbbEffect.Items.BeginUpdate;
  try
    cbbEffect.Items.Clear;
    cbbEffect.Items.Add('Solid Color');
    cbbEffect.Items.Add('Single LED Paint');
    cbbEffect.Items.Add('Rainbow Wave');
    cbbEffect.Items.Add('Knight Rider Scanner');
    cbbEffect.Items.Add('Plasma / Cyberpunk Pulse');
    cbbEffect.Items.Add('Simulated Audio Spectrum');
    cbbEffect.Items.Add('Desktop Ambilight');
  finally
    cbbEffect.Items.EndUpdate;
  end;
  cbbEffect.ItemIndex := Ord(ekRainbow);
  FEffect := ekRainbow;

  FEffectTimer := TTimer.Create(nil);
  FEffectTimer.Interval := 16;  // ~60 FPS
  FEffectTimer.Enabled := False;
  FEffectTimer.OnTimer := EffectTimerTick;

  FFpsWatch := TStopwatch.StartNew;
  CreateAmbilightSurface;
  SetStatus('Not connected. Start OpenRGB with the SDK server enabled ' +
    '(Settings - SDK Server, port 6742), then press Connect. For a test ' +
    'without hardware add an E1.31 virtual device in the OpenRGB settings.');
  UpdateButtons;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  { Free the GDI ambilight surface first, then the timer must stop before
    it could fire against a freed form state. Freeing the client
    disconnects automatically. }
  DestroyAmbilightSurface;
  FreeAndNil(FEffectTimer);
  FreeAndNil(FClient);
end;

procedure TMainForm.SetStatus(const AText: string);
begin
  lblStatus.Text := AText;
end;

procedure TMainForm.UpdateButtons;
var
  Device: TOpenRGBDevice;
begin
  Device := SelectedDevice;
  if (FClient <> nil) and FClient.Connected then
    btnConnect.Text := 'Disconnect'
  else
    btnConnect.Text := 'Connect';
  btnRefresh.Enabled := (FClient <> nil) and FClient.Connected;
  btnCustomMode.Enabled := Device <> nil;
  btnStream.Enabled := Device <> nil;
  btnClearPaint.Enabled := (Device <> nil) and (Length(FPaintedColors) > 0);
  btnActivateMode.Enabled := (Device <> nil) and (cbbMode.Count > 0) and
    (cbbMode.ItemIndex >= 0);
end;

function TMainForm.SelectedDevice: TOpenRGBDevice;
var
  Idx: Integer;
begin
  Result := nil;
  if FClient = nil then
    Exit;
  Idx := lstDevices.ItemIndex;
  if (Idx >= 0) and (Idx < FClient.Devices.Count) then
    Result := FClient.Devices[Idx];
end;

{--------------------------------------------------------------------------*\
 | Effect engine (60 FPS timer -> SetDeviceColors / SetZoneColors)          |
\*--------------------------------------------------------------------------}

function TMainForm.StartStreaming: Boolean;
var
  Device: TOpenRGBDevice;
begin
  Result := False;
  if FStreaming then
    Exit(True);
  Device := SelectedDevice;
  if Device = nil then
    Exit;
  if Device.LedCount = 0 then
  begin
    SetStatus(Format('%s reports no LEDs - nothing to stream.', [Device.Name]));
    Exit;
  end;
  { Custom mode enables per-LED updates; without it most devices ignore
    UPDATELEDS while running one of their hardware modes. }
  if chkAutoCustomMode.IsChecked then
  begin
    try
      FClient.SetCustomMode(Device);
      SetStatus(Format('%s switched to custom mode.', [Device.Name]));
    except
      on E: Exception do
      begin
        SetStatus('Custom mode failed: ' + E.Message);
        Exit;
      end;
    end;
  end;
  FPhase := 0;
  FFrames := 0;
  FPacketsBase := FClient.PacketsSent;
  FFpsWatch := TStopwatch.StartNew;
  FStreaming := True;
  if FEffectTimer <> nil then
    FEffectTimer.Enabled := True;
  btnStream.Text := 'Stop effect engine';
  lblFps.Text := 'Streaming...';
  Result := True;
end;

procedure TMainForm.StopStreaming(const AReason: string);
begin
  FStreaming := False;
  if FEffectTimer <> nil then
    FEffectTimer.Enabled := False;
  btnStream.Text := 'Start effect engine';
  lblFps.Text := 'Engine stopped.';
  if AReason <> '' then
    SetStatus(AReason);
end;

procedure TMainForm.btnStreamClick(Sender: TObject);
begin
  if FBusy then
    Exit;
  if FStreaming then
    StopStreaming('Effect engine stopped. Painted colors stay on the device.')
  else if StartStreaming then
    SetStatus(Format('Streaming "%s" to %s at ~60 FPS.',
      [cbbEffect.Items[cbbEffect.ItemIndex], SelectedDevice.Name]));
end;

procedure TMainForm.EffectTimerTick(Sender: TObject);
var
  Frame: TArray<TOpenRGBColor>;
  Elapsed: Int64;
begin
  if FInTick then
    Exit;
  FInTick := True;
  try
    try
      { The speed slider scales the animation phase, not the timer rate -
        the packet cadence stays a steady ~60 FPS. }
      FPhase := FPhase + FEffectTimer.Interval / 1000.0 *
        (trkSpeed.Value / 5.0);
      ComputeFrame(Frame);
      if Length(Frame) > 0 then
      begin
        FDisplayColors := Frame;
        SendColors(Frame);
      end;
      pbLeds.Repaint;
      Inc(FFrames);
      Elapsed := FFpsWatch.ElapsedMilliseconds;
      if Elapsed >= 500 then
      begin
        UpdateFpsLabel(Elapsed);
        FFrames := 0;
        FPacketsBase := FClient.PacketsSent;
        FFpsWatch := TStopwatch.StartNew;
      end;
    except
      on E: Exception do
        StopStreaming('Streaming stopped: ' + E.Message);
    end;
  finally
    FInTick := False;
  end;
end;

procedure TMainForm.SendColors(const AColors: array of TOpenRGBColor);
var
  Device: TOpenRGBDevice;
begin
  Device := SelectedDevice;
  if Device = nil then
    Exit;
  { Whole device -> one UPDATELEDS packet; single zone -> UPDATEZONELEDS. }
  if FViewZoneIndex < 0 then
    FClient.SetDeviceColors(Device, AColors)
  else
    FClient.SetZoneColors(Device, FViewZoneIndex, AColors);
end;

procedure TMainForm.ComputeFrame(var AColors: TArray<TOpenRGBColor>);
var
  I, BarIdx, BarLen, Bars, N: Integer;
  LedInBar: Integer;
  Level: Single;
  Tail, ScanPos, Dist, Intensity: Double;
  Scanner: TOpenRGBColor;
begin
  N := FViewLedCount;
  SetLength(AColors, N);
  if N = 0 then
    Exit;
  case FEffect of
    ekSolid:
      for I := 0 to N - 1 do
        AColors[I] := FSolidColor;

    ekPaint:
      begin
        if Length(FPaintedColors) = N then
          for I := 0 to N - 1 do
            AColors[I] := FPaintedColors[I]
        else
          for I := 0 to N - 1 do
            AColors[I] := TOpenRGBColor.Create(0, 0, 0);
      end;

    ekRainbow:
      for I := 0 to N - 1 do
        AColors[I] := HSVToColor(Frac(I / N + FPhase * 0.18) * 360, 1, 1);

    ekKitt:
      begin
        Scanner := FPaintColor;
        Tail := Max(4.0, N / 5.0);
        ScanPos := TrianglePhase(FPhase) * (N - 1);
        for I := 0 to N - 1 do
        begin
          Dist := Abs(I - ScanPos);
          Intensity := Exp(-Dist / Tail * 3.0);
          AColors[I] := TOpenRGBColor.Create(Round(Scanner.R * Intensity),
            Round(Scanner.G * Intensity), Round(Scanner.B * Intensity));
        end;
      end;

    ekPlasma:
      for I := 0 to N - 1 do
      begin
        Level := 0.5 + 0.5 * Sin(I * 0.35 + FPhase * 6.0);
        Level := Clamp01(Level + 0.3 * Sin(I * 0.09 - FPhase * 3.1));
        AColors[I] := BlendColors(TOpenRGBColor.Create(255, 0, 144),
          TOpenRGBColor.Create(0, 229, 255), Level);
      end;

    ekSpectrum:
      begin
        Bars := BarCount(N);
        if Length(FSpecLevels) <> Bars then
        begin
          SetLength(FSpecLevels, Bars);
          for I := 0 to Bars - 1 do
            FSpecLevels[I] := 0.0;
        end;
        BarLen := Max(1, N div Bars);
        { Random peaks plus exponential decay read as a crude VU meter. }
        for BarIdx := 0 to Bars - 1 do
        begin
          if Random < 0.14 then
            FSpecLevels[BarIdx] := 0.45 + Random * 0.55
          else
            FSpecLevels[BarIdx] := Max(0.06, FSpecLevels[BarIdx] * 0.86);
        end;
        for I := 0 to N - 1 do
        begin
          BarIdx := Min(I div BarLen, Bars - 1);
          LedInBar := I mod BarLen;
          Level := FSpecLevels[BarIdx];
          if (LedInBar + 1) / BarLen <= Level then
            AColors[I] := HSVToColor(130 - 110 * Level, 1,
              0.25 + 0.75 * Level)
          else
            AColors[I] := TOpenRGBColor.Create(18, 18, 24);
        end;
      end;

    ekAmbilight:
      ComputeAmbilightFrame(AColors);
  end;
end;

{--------------------------------------------------------------------------*\
 | Desktop Ambilight: zero-overhead GDI screen capture                      |
 |                                                                          |
 | The primary monitor is downscaled once per frame into a 64x36 top-down   |
 | DIB Section created in FormCreate. Because the DIB lives in RAM we can   |
 | read the pixels directly through FAmbilightBits - no slow GetPixel and   |
 | no TBitmap.Map round trip.                                               |
\*--------------------------------------------------------------------------}

procedure TMainForm.CreateAmbilightSurface;
var
  BitmapInfo: TBitmapInfo;
  BitsPtr: Pointer;
begin
  FAmbilightBits := nil;
  FAmbilightBitmap := 0;
  FAmbilightDC := CreateCompatibleDC(0);
  if FAmbilightDC = 0 then
    Exit;
  FillChar(BitmapInfo, SizeOf(BitmapInfo), 0);
  BitmapInfo.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
  BitmapInfo.bmiHeader.biWidth := AmbilightWidth;
  BitmapInfo.bmiHeader.biHeight := -AmbilightHeight;  // negative = top-down
  BitmapInfo.bmiHeader.biPlanes := 1;
  BitmapInfo.bmiHeader.biBitCount := 32;
  BitmapInfo.bmiHeader.biCompression := BI_RGB;
  BitsPtr := nil;
  FAmbilightBitmap := CreateDIBSection(FAmbilightDC, BitmapInfo,
    DIB_RGB_COLORS, BitsPtr, 0, 0);
  if FAmbilightBitmap = 0 then
  begin
    DeleteDC(FAmbilightDC);
    FAmbilightDC := 0;
    Exit;
  end;
  FAmbilightBits := PRGBQuad(BitsPtr);
  SelectObject(FAmbilightDC, FAmbilightBitmap);
end;

procedure TMainForm.DestroyAmbilightSurface;
begin
  if FAmbilightBitmap <> 0 then
  begin
    DeleteObject(FAmbilightBitmap);
    FAmbilightBitmap := 0;
    FAmbilightBits := nil;
  end;
  if FAmbilightDC <> 0 then
  begin
    DeleteDC(FAmbilightDC);
    FAmbilightDC := 0;
  end;
end;

procedure TMainForm.CaptureScreen;
var
  ScreenDC: HDC;
begin
  if (FAmbilightDC = 0) or (FAmbilightBits = nil) then
    Exit;
  ScreenDC := GetDC(0);
  if ScreenDC = 0 then
    Exit;
  try
    { COLORONCOLOR drops samples while downscaling - fast and free of the
      halos a halftone mode would produce at this scale. }
    SetStretchBltMode(FAmbilightDC, COLORONCOLOR);
    StretchBlt(FAmbilightDC, 0, 0, AmbilightWidth, AmbilightHeight,
      ScreenDC, 0, 0, GetSystemMetrics(SM_CXSCREEN),
      GetSystemMetrics(SM_CYSCREEN), SRCCOPY);
  finally
    ReleaseDC(0, ScreenDC);
  end;
end;

function TMainForm.AverageRegion(AX, AY, ASpanX, ASpanY: Integer): TOpenRGBColor;
var
  DX, DY, SumR, SumG, SumB, SampleCount: Integer;
  RowBase, Quad: PRGBQuad;
begin
  { Averages one rectangular region of the 64x36 capture. The DIB quads are
    stored as B, G, R, Reserved (BI_RGB 32-bit memory layout). }
  if ASpanX < 1 then
    ASpanX := 1;
  if ASpanY < 1 then
    ASpanY := 1;
  if AX + ASpanX > AmbilightWidth then
    ASpanX := AmbilightWidth - AX;
  if AY + ASpanY > AmbilightHeight then
    ASpanY := AmbilightHeight - AY;
  if (ASpanX < 1) or (ASpanY < 1) or (AX < 0) or (AY < 0) or
     (FAmbilightBits = nil) then
    Exit(TOpenRGBColor.Create(0, 0, 0));
  SumR := 0;
  SumG := 0;
  SumB := 0;
  SampleCount := 0;
  for DY := 0 to ASpanY - 1 do
  begin
    RowBase := FAmbilightBits;
    Inc(RowBase, (AY + DY) * AmbilightWidth + AX);
    for DX := 0 to ASpanX - 1 do
    begin
      Quad := RowBase;
      Inc(Quad, DX);
      Inc(SumB, Quad.rgbBlue);
      Inc(SumG, Quad.rgbGreen);
      Inc(SumR, Quad.rgbRed);
      Inc(SampleCount);
    end;
  end;
  if SampleCount = 0 then
    Result := TOpenRGBColor.Create(0, 0, 0)
  else
    Result := TOpenRGBColor.Create(SumR div SampleCount,
      SumG div SampleCount, SumB div SampleCount);
end;

procedure TMainForm.ComputeAmbilightFrame(var AColors: TArray<TOpenRGBColor>);
var
  Targets: TArray<TOpenRGBColor>;
  I, X0, X1, Y0, Y1, LedIdx, MatrixRow, MatrixCol: Integer;
  Device: TOpenRGBDevice;
  Zone: TOpenRGBZone;
  Factor: Single;
  IsMatrix: Boolean;
begin
  CaptureScreen;
  SetLength(Targets, Length(AColors));

  { 2D matrix zone: every matrix cell mirrors its own piece of the desktop,
    so a keyboard matrix shows a real 2D miniature of the screen. Cells
    without an LED (map value -1) are skipped. }
  IsMatrix := False;
  Device := SelectedDevice;
  if (Device <> nil) and (FViewZoneIndex >= 0) and
     (FViewZoneIndex < Device.Zones.Count) then
  begin
    Zone := Device.Zones[FViewZoneIndex];
    if Zone.Matrix <> nil then
    begin
      IsMatrix := True;
      for MatrixRow := 0 to Zone.Matrix.Height - 1 do
        for MatrixCol := 0 to Zone.Matrix.Width - 1 do
        begin
          LedIdx := Zone.Matrix.LedIndexAt(MatrixRow, MatrixCol);
          if (LedIdx >= 0) and (LedIdx < Length(Targets)) then
          begin
            X0 := (MatrixCol * AmbilightWidth) div Zone.Matrix.Width;
            X1 := ((MatrixCol + 1) * AmbilightWidth) div Zone.Matrix.Width;
            Y0 := (MatrixRow * AmbilightHeight) div Zone.Matrix.Height;
            Y1 := ((MatrixRow + 1) * AmbilightHeight) div Zone.Matrix.Height;
            Targets[LedIdx] := AverageRegion(X0, Y0, X1 - X0, Y1 - Y0);
          end;
        end;
    end;
  end;

  if not IsMatrix then
  begin
    { 1D strip (linear zone or whole device): the LEDs spread horizontally
      across the capture width, each averaging the full pixel column band.
      With a single LED this degenerates to the average of the whole image. }
    for I := 0 to High(Targets) do
    begin
      X0 := (I * AmbilightWidth) div Length(Targets);
      X1 := ((I + 1) * AmbilightWidth) div Length(Targets);
      Targets[I] := AverageRegion(X0, 0, X1 - X0, AmbilightHeight);
    end;
  end;

  { Soft color transitions: blend each LED towards the fresh sample so
    scene cuts fade instead of strobing. The speed slider doubles as the
    smoothing strength: 1 -> 0.15 (dreamy), 10 -> 0.85 (snappy). }
  Factor := 0.15 + 0.70 * (trkSpeed.Value - 1) / 9.0;
  if Length(FAmbilightPrev) <> Length(Targets) then
  begin
    SetLength(FAmbilightPrev, Length(Targets));
    for I := 0 to High(Targets) do
      FAmbilightPrev[I] := Targets[I];
  end;
  for I := 0 to High(Targets) do
  begin
    AColors[I] := BlendColors(FAmbilightPrev[I], Targets[I], Factor);
    FAmbilightPrev[I] := AColors[I];
  end;
end;

procedure TMainForm.UpdateFpsLabel(AElapsedMs: Int64);
var
  Fps, Pps: Double;
begin
  if AElapsedMs <= 0 then
    AElapsedMs := 1;
  Fps := FFrames * 1000.0 / AElapsedMs;
  Pps := (FClient.PacketsSent - FPacketsBase) * 1000.0 / AElapsedMs;
  lblFps.Text := Format('%.1f FPS'#13#10'%.0f packets/s'#13#10'%d LEDs - protocol v%d',
    [Fps, Pps, FViewLedCount, FClient.ProtocolVersion]);
end;

procedure TMainForm.cbbEffectChange(Sender: TObject);
begin
  if (cbbEffect.ItemIndex < 0) or
     (cbbEffect.ItemIndex > Ord(High(TEffectKind))) then
    Exit;
  FEffect := TEffectKind(cbbEffect.ItemIndex);
  FSpecLevels := nil;  // rebuilt on the next spectrum frame
  pbLeds.Repaint;
end;

{--------------------------------------------------------------------------*\
 | Connection                                                               |
\*--------------------------------------------------------------------------}

procedure TMainForm.btnConnectClick(Sender: TObject);
var
  Port: Integer;
  Device: TOpenRGBDevice;
begin
  if FBusy then
    Exit;

  if FClient.Connected then
  begin
    StopStreaming('');
    FClient.Disconnect;
    ClearInspector;
    SetStatus('Disconnected.');
    UpdateButtons;
    Exit;
  end;

  FBusy := True;
  btnConnect.Enabled := False;
  SetStatus(Format('Connecting to %s:%s ...',
    [edtHost.Text.Trim, edtPort.Text]));
  try
    Port := StrToIntDef(edtPort.Text, OPENRGB_DEFAULT_PORT);
    if (Port < 1) or (Port > 65535) then
      raise EOpenRGBError.CreateFmt('Invalid port: %s', [edtPort.Text]);
    FClient.Host := edtHost.Text.Trim;
    FClient.Port := Port;
    FClient.Connect;
    FClient.GetAllDevices;
    FillDeviceList;
    if FClient.Devices.Count > 0 then
    begin
      SelectDevice(0);
      { Start something pretty immediately - the showcase moment. }
      if StartStreaming then
      begin
        Device := SelectedDevice;
        if FClient.ServerName <> '' then
          SetStatus(Format('Connected to %s (protocol v%d) - %d devices. ' +
            'Rainbow Wave is streaming to "%s" (%s, %d LEDs).',
            [FClient.ServerName, FClient.ProtocolVersion,
             FClient.Devices.Count, Device.Name, Device.DeviceTypeName,
             Device.LedCount]))
        else
          SetStatus(Format('Connected (protocol v%d) - %d devices. ' +
            'Rainbow Wave is streaming to "%s" (%s, %d LEDs).',
            [FClient.ProtocolVersion, FClient.Devices.Count, Device.Name,
             Device.DeviceTypeName, Device.LedCount]));
      end;
    end
    else
      SetStatus(Format('Connected (protocol v%d) - the server reports no ' +
        'devices yet. Press "Refresh devices" once OpenRGB finished ' +
        'detection, or add an E1.31 virtual device.', [FClient.ProtocolVersion]));
  except
    on E: Exception do
    begin
      ClearInspector;
      SetStatus('Connection failed: ' + E.Message);
    end;
  end;
  FBusy := False;
  btnConnect.Enabled := True;
  UpdateButtons;
end;

procedure TMainForm.btnRefreshClick(Sender: TObject);
begin
  if (not FClient.Connected) or FBusy then
    Exit;
  FBusy := True;
  try
    try
      { GetAllDevices invalidates all cached device objects, so any running
        stream has to stop first. }
      StopStreaming('');
      FClient.GetAllDevices;
      FillDeviceList;
      if FClient.Devices.Count > 0 then
        SelectDevice(0)
      else
        ClearInspector;
      SetStatus(Format('Device list refreshed: %d devices (protocol v%d).',
        [FClient.Devices.Count, FClient.ProtocolVersion]));
    except
      on E: Exception do
        SetStatus('Refresh failed: ' + E.Message);
    end;
  finally
    FBusy := False;
  end;
end;

procedure TMainForm.edtPortKeyDown(Sender: TObject; var Key: Word;
  var KeyChar: Char; Shift: TShiftState);
begin
  if KeyChar = #13 then
    btnConnectClick(Sender);
end;

{--------------------------------------------------------------------------*\
 | Device inspector                                                         |
\*--------------------------------------------------------------------------}

procedure TMainForm.ClearInspector;
begin
  lstZones.Items.Clear;
  cbbMode.Items.Clear;
  cbbMode.ItemIndex := -1;
  lblModeInfo.Text := '';
  FViewZoneIndex := -1;
  FViewLedCount := 0;
  FDisplayColors := nil;
  FPaintedColors := nil;
  FSpecLevels := nil;
  FCells := nil;
  pbLeds.Repaint;
  UpdateButtons;
end;

procedure TMainForm.FillDeviceList;
var
  I: Integer;
  Device: TOpenRGBDevice;
begin
  lstDevices.BeginUpdate;
  try
    lstDevices.Items.Clear;
    for I := 0 to FClient.Devices.Count - 1 do
    begin
      Device := FClient.Devices[I];
      lstDevices.Items.Add(Format('%s (%s, %d LEDs)',
        [Device.Name, Device.DeviceTypeName, Device.LedCount]));
    end;
  finally
    lstDevices.EndUpdate;
  end;
end;

procedure TMainForm.SelectDevice(AIndex: Integer);
var
  Device: TOpenRGBDevice;
begin
  lstDevices.ItemIndex := AIndex;
  Device := SelectedDevice;
  if Device = nil then
  begin
    ClearInspector;
    Exit;
  end;
  FillZoneList(Device);
  FillModeList(Device);
  InitViewBuffers(Device);
  pbLeds.Repaint;
  UpdateButtons;
end;

procedure TMainForm.FillZoneList(const ADevice: TOpenRGBDevice);
var
  I: Integer;
  Zone: TOpenRGBZone;
begin
  lstZones.BeginUpdate;
  try
    lstZones.Items.Clear;
    lstZones.Items.Add(Format('All LEDs (%d)', [ADevice.LedCount]));
    for I := 0 to ADevice.Zones.Count - 1 do
    begin
      Zone := ADevice.Zones[I];
      lstZones.Items.Add(Format('%d: %s (%s, %d LEDs)',
        [I, Zone.Name, OpenRGBZoneTypeToString(Zone.ZoneTypeIndex),
         Zone.LedCount]));
    end;
    lstZones.ItemIndex := 0;
  finally
    lstZones.EndUpdate;
  end;
  FViewZoneIndex := -1;
end;

procedure TMainForm.FillModeList(const ADevice: TOpenRGBDevice);
var
  I: Integer;
  Mode: TOpenRGBMode;
  Info: string;
begin
  cbbMode.BeginUpdate;
  try
    cbbMode.Items.Clear;
    for I := 0 to ADevice.Modes.Count - 1 do
      cbbMode.Items.Add(ADevice.Modes[I].Name);
    if (ADevice.ActiveMode >= 0) and (ADevice.ActiveMode < cbbMode.Count) then
      cbbMode.ItemIndex := ADevice.ActiveMode;
  finally
    cbbMode.EndUpdate;
  end;

  if ADevice.Modes.Count = 0 then
    lblModeInfo.Text := 'This device exposes no hardware modes.'
  else
  begin
    if ADevice.ActiveModeName <> '' then
      Info := 'Active mode: ' + ADevice.ActiveModeName
    else
      Info := 'Active mode: (none)';
    if cbbMode.ItemIndex >= 0 then
    begin
      Mode := ADevice.Modes[cbbMode.ItemIndex];
      if Mode.HasSpeed then
        Info := Info + Format(#13#10'Speed: %d (range %d..%d)',
          [Mode.Speed, Mode.SpeedMin, Mode.SpeedMax]);
      if Mode.HasPerLedColor then
        Info := Info + #13#10'Supports per-LED colors.';
    end;
    lblModeInfo.Text := Info;
  end;
end;

procedure TMainForm.InitViewBuffers(const ADevice: TOpenRGBDevice);
var
  I, Offset: Integer;
begin
  if FViewZoneIndex < 0 then
    FViewLedCount := ADevice.LedCount
  else if FViewZoneIndex < ADevice.Zones.Count then
    FViewLedCount := ADevice.Zones[FViewZoneIndex].LedCount
  else
    FViewLedCount := 0;

  Offset := 0;
  if FViewZoneIndex >= 0 then
    Offset := ADevice.Zones[FViewZoneIndex].StartIndex;

  SetLength(FDisplayColors, FViewLedCount);
  SetLength(FPaintedColors, FViewLedCount);
  { Seed the preview with the colors OpenRGB currently reports. }
  for I := 0 to FViewLedCount - 1 do
  begin
    if (Offset + I < Length(ADevice.Colors)) then
    begin
      FDisplayColors[I] := ADevice.Colors[Offset + I];
      FPaintedColors[I] := ADevice.Colors[Offset + I];
    end
    else
    begin
      FDisplayColors[I] := TOpenRGBColor.Create(0, 0, 0);
      FPaintedColors[I] := TOpenRGBColor.Create(0, 0, 0);
    end;
  end;
  FSpecLevels := nil;
  FCells := nil;  // rebuilt by the next paint
end;

procedure TMainForm.lstDevicesClick(Sender: TObject);
begin
  if lstDevices.ItemIndex < 0 then
    Exit;
  SelectDevice(lstDevices.ItemIndex);
end;

procedure TMainForm.lstZonesClick(Sender: TObject);
var
  Device: TOpenRGBDevice;
  NewZone: Integer;
begin
  Device := SelectedDevice;
  if Device = nil then
    Exit;
  if lstZones.ItemIndex < 0 then
    Exit;
  NewZone := lstZones.ItemIndex - 1;  // item 0 = the whole device
  if NewZone = FViewZoneIndex then
    Exit;
  if NewZone >= Device.Zones.Count then
    Exit;
  FViewZoneIndex := NewZone;
  InitViewBuffers(Device);
  pbLeds.Repaint;
  SetStatus(Format('View switched to: %s.',
    [lstZones.Items[lstZones.ItemIndex]]));
end;

procedure TMainForm.btnCustomModeClick(Sender: TObject);
var
  Device: TOpenRGBDevice;
begin
  Device := SelectedDevice;
  if (Device = nil) or FBusy then
    Exit;
  try
    FClient.SetCustomMode(Device);
    SetStatus(Format('%s switched to custom mode - per-LED updates are ' +
      'now enabled.', [Device.Name]));
  except
    on E: Exception do
      SetStatus('Custom mode failed: ' + E.Message);
  end;
end;

procedure TMainForm.btnActivateModeClick(Sender: TObject);
var
  Device: TOpenRGBDevice;
  ModeIndex: Integer;
begin
  Device := SelectedDevice;
  ModeIndex := cbbMode.ItemIndex;
  if (Device = nil) or (ModeIndex < 0) or FBusy then
    Exit;
  try
    { A streaming effect would fight the hardware mode for the LEDs. }
    StopStreaming('');
    FClient.ActivateMode(Device, ModeIndex);
    Device.ActiveMode := ModeIndex;
    FillModeList(Device);
    SetStatus(Format('Hardware mode "%s" activated on %s. Press "Start ' +
      'effect engine" to stream effects again (custom mode is re-entered ' +
      'automatically).', [Device.Modes[ModeIndex].Name, Device.Name]));
  except
    on E: Exception do
      SetStatus('Mode switch failed: ' + E.Message);
  end;
end;

{--------------------------------------------------------------------------*\
 | Color interactions (solid panel, paint color, clear)                     |
\*--------------------------------------------------------------------------}

procedure TMainForm.pnlSolidChange(Sender: TObject);
var
  Frame: TArray<TOpenRGBColor>;
  I: Integer;
begin
  FSolidColor := TOpenRGBColor.FromAlphaColor(pnlSolid.Color);
  if FEffect <> ekSolid then
    Exit;
  if (FClient = nil) or (not FClient.Connected) then
    Exit;
  { Live update while the user drags the color panel, throttled to ~30
    packets/s so the TCP link is not flooded. }
  if FSolidWatch.ElapsedMilliseconds < 30 then
    Exit;
  FSolidWatch := TStopwatch.StartNew;
  SetLength(Frame, FViewLedCount);
  for I := 0 to High(Frame) do
    Frame[I] := FSolidColor;
  FDisplayColors := Frame;
  try
    if Length(Frame) > 0 then
      SendColors(Frame);
  except
    on E: Exception do
      if FStreaming then
        StopStreaming('Streaming stopped: ' + E.Message)
      else
        SetStatus('Color update failed: ' + E.Message);
  end;
  pbLeds.Repaint;
end;

procedure TMainForm.btnClearPaintClick(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to High(FPaintedColors) do
  begin
    FPaintedColors[I] := TOpenRGBColor.Create(0, 0, 0);
    if I < Length(FDisplayColors) then
      FDisplayColors[I] := FPaintedColors[I];
  end;
  try
    if Length(FPaintedColors) > 0 then
      SendColors(FPaintedColors);
  except
    on E: Exception do
      SetStatus('Clear failed: ' + E.Message);
  end;
  pbLeds.Repaint;
end;

procedure TMainForm.cbbPaintChange(Sender: TObject);
begin
  { New paint / scanner color - used by Single LED Paint, the Knight Rider
    scanner and any future interactive tooling. }
  FPaintColor := TOpenRGBColor.FromAlphaColor(cbbPaint.Color);
end;

{--------------------------------------------------------------------------*\
 | Interactive LED preview (TPaintBox): draw + click & drag painting        |
\*--------------------------------------------------------------------------}

procedure TMainForm.BuildCells;
var
  I, Col, Row, Count, Cols, Rows, Gap, Cell: Integer;
  CellW, CellH, AvailW, AvailH, OffX, OffY: Single;
begin
  Count := Length(FDisplayColors);
  if Count = 0 then
  begin
    FCells := nil;
    Exit;
  end;
  Gap := 4;
  AvailW := pbLeds.Width - 16;
  AvailH := pbLeds.Height - 24;  // leave room for the title row
  Cols := Trunc((AvailW + Gap) / (26 + Gap));
  Cols := Max(1, Min(Cols, Count));
  Rows := Ceil(Count / Cols);
  CellW := (AvailW - (Cols - 1) * Gap) / Cols;
  CellH := (AvailH - (Rows - 1) * Gap) / Rows;
  Cell := Trunc(Min(CellW, CellH));
  Cell := Max(6, Min(Cell, 26));
  OffX := (pbLeds.Width - (Cols * Cell + (Cols - 1) * Gap)) / 2;
  OffY := 20 + Max(0, (pbLeds.Height - 24 -
    (Rows * Cell + (Rows - 1) * Gap)) / 2);
  SetLength(FCells, Count);
  for I := 0 to Count - 1 do
  begin
    Col := I mod Cols;
    Row := I div Cols;
    FCells[I] := RectF(OffX + Col * (Cell + Gap), OffY + Row * (Cell + Gap),
      OffX + Col * (Cell + Gap) + Cell, OffY + Row * (Cell + Gap) + Cell);
  end;
end;

procedure TMainForm.pbLedsPaint(Sender: TObject; ACanvas: TCanvas);
var
  I: Integer;
  R, Core, TitleRect: TRectF;
  Inset: Single;
  Device: TOpenRGBDevice;
  Suffix: string;
begin
  BuildCells;
  ACanvas.Fill.Color := PreviewBackground;
  ACanvas.FillRect(RectF(0, 0, pbLeds.Width, pbLeds.Height), 8, 8,
    AllCorners, 1);
  Device := SelectedDevice;
  if (Device <> nil) and (FViewZoneIndex >= 0) and
     (FViewZoneIndex < Device.Zones.Count) then
    Suffix := Format(' - zone: %s', [Device.Zones[FViewZoneIndex].Name])
  else
    Suffix := '';
  TitleRect := RectF(12, 4, pbLeds.Width - 12, 22);
  ACanvas.Fill.Color := PreviewText;
  if Device <> nil then
    ACanvas.FillText(TitleRect, Format('%s - %d LEDs%s',
      [Device.Name, Length(FDisplayColors), Suffix]), False, 1, [],
      TTextAlign.Leading, TTextAlign.Leading)
  else
    ACanvas.FillText(TitleRect, 'No device selected', False, 1, [],
      TTextAlign.Leading, TTextAlign.Leading);
  for I := 0 to High(FCells) do
  begin
    R := FCells[I];
    ACanvas.Fill.Color := PreviewCellShadow;
    ACanvas.FillRect(RectF(R.Left - 2, R.Top - 2, R.Right + 2, R.Bottom + 2),
      5, 5, AllCorners, 1);
    ACanvas.Fill.Color := FDisplayColors[I].ToAlphaColor;
    ACanvas.FillRect(R, 5, 5, AllCorners, 1);
    Inset := (R.Width + R.Height) * 0.18;
    Core := RectF(R.Left + Inset, R.Top + Inset, R.Right - Inset,
      R.Bottom - Inset);
    if (Core.Width > 1) and (Core.Height > 1) then
    begin
      ACanvas.Fill.Color := PreviewGlow;
      ACanvas.FillRect(Core, 3, 3, AllCorners, 0.20);
    end;
  end;
end;

function TMainForm.HitTestLed(X, Y: Single): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(FCells) do
    if FCells[I].Contains(TPointF.Create(X, Y)) then
      Exit(I);
end;

function TMainForm.AbsoluteLedIndex(ALocalIndex: Integer): Integer;
var
  Device: TOpenRGBDevice;
begin
  Result := ALocalIndex;
  if FViewZoneIndex < 0 then
    Exit;
  Device := SelectedDevice;
  if (Device <> nil) and (FViewZoneIndex < Device.Zones.Count) then
    Inc(Result, Device.Zones[FViewZoneIndex].StartIndex);
end;

procedure TMainForm.PaintLed(ALocalIndex: Integer);
var
  Device: TOpenRGBDevice;
begin
  Device := SelectedDevice;
  if (Device = nil) or (ALocalIndex < 0) or
     (ALocalIndex >= Length(FDisplayColors)) then
    Exit;
  FDisplayColors[ALocalIndex] := FPaintColor;
  if Length(FPaintedColors) = Length(FDisplayColors) then
    FPaintedColors[ALocalIndex] := FPaintColor;
  try
    { One UPDATESINGLELED packet per painted LED. }
    FClient.SetSingleLED(Device, AbsoluteLedIndex(ALocalIndex), FPaintColor);
  except
    on E: Exception do
      if FStreaming then
        StopStreaming('Painting stopped: ' + E.Message)
      else
        SetStatus('Paint failed: ' + E.Message);
  end;
  pbLeds.Repaint;
end;

procedure TMainForm.pbLedsMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
var
  Led: Integer;
begin
  if (FClient = nil) or (not FClient.Connected) or (SelectedDevice = nil) then
    Exit;
  { Painting from another effect switches to paint mode automatically so
    the animation does not overwrite what the user draws. }
  if FEffect <> ekPaint then
  begin
    FEffect := ekPaint;
    cbbEffect.ItemIndex := Ord(ekPaint);
  end;
  Led := HitTestLed(X, Y);
  if Led < 0 then
    Exit;
  FPainting := True;
  FLastPaintedCell := Led;
  PaintLed(Led);
end;

procedure TMainForm.pbLedsMouseMove(Sender: TObject; Shift: TShiftState;
  X, Y: Single);
var
  Led: Integer;
begin
  if (not FPainting) or (not (ssLeft in Shift)) then
  begin
    FPainting := False;
    Exit;
  end;
  Led := HitTestLed(X, Y);
  if (Led >= 0) and (Led <> FLastPaintedCell) then
  begin
    FLastPaintedCell := Led;
    PaintLed(Led);
  end;
end;

procedure TMainForm.pbLedsMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Single);
begin
  FPainting := False;
  FLastPaintedCell := -1;
end;

procedure TMainForm.pbLedsMouseLeave(Sender: TObject);
begin
  FPainting := False;
  FLastPaintedCell := -1;
end;

end.

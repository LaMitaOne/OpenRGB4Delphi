# OpenRGB4Delphi v1.0
   
A zero-dependency, pure Object Pascal client library and real-time FireMonkey showcase for the **OpenRGB SDK** (Delphi 11 / 12 / 13, Win64).   
   
Built using only standard Delphi RTL units (`System.Net.Socket`), with precompiled binaries and full source included—no external libraries or installations required. (except OpenRGB itself)    
            
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/LaMitaOne/OpenRGB4Delphi)    
      
<img height="600" alt="Unbenannt" src="https://github.com/user-attachments/assets/93bf8399-8f6d-4a00-804d-c0748eacd222" />

OpenRGB: https://openrgb.org/      
   

---   
   
## ✨ Core Features (`OpenRGB.Client.pas`)   
   
- **Zero External Dependencies:** Pure Delphi TCP socket implementation (`System.Net.Socket`)—no Indy, no third-party network libraries, no DLLs.
- **Full OpenRGB SDK Protocol Support (v0 – v6):** Automatic protocol version negotiation during handshake and support for modern controller metadata (vendors, serials, locations, modes, zones, segments, and 2D LED matrices).
- **Granular LED Control:**
  - Update an entire device in a single packet (`SetDeviceColor` / `SetDeviceColors`)
  - Update individual zones (`SetZoneColor` / `SetZoneColors`)
  - Address single LEDs directly (`SetSingleLED`)
- **Hardware Mode & Profile Management:** Switch between native device hardware modes, enter `Direct` / `Custom` mode automatically, and save profiles directly to controller memory.
- **Responsive & Safe:** Configurable socket timeouts and clean binary parsing so the UI never hangs if OpenRGB is offline.

---

## 🎨 FMX Showcase Demo (`OpenRGBSample.exe`)

The repository includes a ready-to-run FireMonkey demo application to inspect devices and stream real-time effects at ~40–60 FPS:

- **Device, Zone & Mode Inspector:** Browse connected controllers, inspect zones and 2D matrix layouts, and switch native hardware modes on the fly.
- **Interactive Live LED Preview & Painter:** Built-in real-time LED matrix/strip visualizer right inside the app. Click and drag across individual LEDs to paint custom colors directly onto your hardware.
- **Real-Time Effect Engine:**
  - **Solid Color:** Live color picker updates while dragging.
  - **Single LED Paint:** Interactive per-LED pixel painter.
  - **Rainbow Wave:** Smooth scrolling spectrum across zones or full devices.
  - **K.I.T.T. Scanner:** Classic Knight Rider sweep with customizable color and trailing fade.
  - **Cyberpunk Pulse:** Dual-color animated sine wave.
  - **Simulated Spectrum:** Beat-reactive VU-meter style visualizer.
  - **Desktop Ambilight:** Zero-overhead WinAPI screen capture (`64×36` DIBSection) that maps your live screen colors in 1D (strips) or 2D (keyboard matrices) with adjustable smoothing.
   
---  
   
## 🚀 Quick Start (Even Without RGB Hardware!)
  
1. Download and launch **OpenRGB** (portable version works out of the box).
2. *(Optional – if you don't own physical RGB hardware)*:
   - Go to **Settings → E1.31 Devices** in OpenRGB and add a virtual controller (e.g., IP `127.0.0.1`, `147` LEDs, or use a virtual keyboard layout), click **Save**, and click **Rescan Devices**.
   - On the **Devices** tab, click **Toggle LED View** at the bottom to watch the virtual LEDs react in real time.
3. Go to the **SDK Server** tab in OpenRGB and click **Start Server** (default port `6742`).
4. Run `OpenRGB4Delphi_Demo.exe` and click **Connect**.
  
---  
   
## 📄 License   
   
MIT License — feel free to use, modify, and integrate into your own Delphi projects.    

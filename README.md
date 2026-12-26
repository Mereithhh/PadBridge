# PadBridge

Native macOS USB XInput / HID gamepad telemetry studio, custom mapper, and zero-jitter DSU 1001 bridge.

原生 macOS 手柄硬件示波仪、自定义映射与零延迟 DSU 1001 桥接工具（Swift + IOKit，零内核扩展）。

![PadBridge Dashboard](Assets/screenshot-dashboard.png)

## Why PadBridge?

- **Wired USB XInput on macOS without kexts / DriverKit**: macOS does not natively bind wired Xbox 360 / XInput controllers (`Class 0xFF / SubClass 0x5D / Protocol 0x01`, including 8BitDo, GameSir, Flydigi, and wired Xbox 360 pads). PadBridge reads the USB interrupt endpoint directly through native `IOKit` (`250 Hz / 4 ms`) and forwards inputs over **DSU / Cemuhook 1001** (`127.0.0.1:26760`).
- **App Nap Immune & Zero Background UI Overhead**: Uses `ProcessInfo.beginActivity(.latencyCritical)` + `NSAppSleepDisabled` + `QOS_CLASS_USER_INTERACTIVE` USB & UDP threads so background polling stays rock-solid (`avg ~8.0 ms, max ~8.2 ms` idle keepalive, `4 ms` active USB push) even while running behind fullscreen games, while pausing SwiftUI redraws (`~0%` UI CPU) when hidden or minimized to the menu bar.
- **Tactile Telemetry Cockpit**:
  - Real-time interactive controller visualizer (Switch position / Xbox label toggle, linear LT/RT trigger meters)
  - Dual 72-sector polar stick radars (Circularity Error %, deadzone ring, glowing trail)
  - Live inter-packet latency oscilloscope (`4 ms / 8 ms / 16.6 ms` guides) + wired vs. Bluetooth comparison snapshots
- **Custom Mapping & Multi-Profile Engine**:
  - Per-button remapping, one-click Switch ↔ Xbox ABXY swap
  - `Hold`, `Toggle` (e.g. one-tap sprint), and `Turbo` (4–30 Hz auto-fire) modes
  - Independent Left/Right stick inner/outer deadzones, response curves (`Linear`, `Precision`, `Aggressive`), axis inversion, JSON import/export
- **HID Hardware Controls & Keyboard/Mouse Mode**:
  - Generic `IOHIDManager` fallback reader for controllers skipped by `GCController`
  - Dual-motor rumble lab (USB XInput OUT & DualSense HID)
  - Sony DualSense RGB lightbar & adaptive trigger resistance presets (`Off`, `Bow`, `Click`, `Vibration`) + 6-axis IMU passthrough to DSU 1001
  - Optional `CGEvent` Gamepad → Keyboard & Mouse mode (opt-in Accessibility permission)
  - One-click DSU setup for **MacNativeGames** (*Breath of the Wild* / *Tears of the Kingdom*) + ready for **Ryujinx**, **Dolphin**, and **Cemu**

## Requirements

- macOS 14.0+ (Apple Silicon recommended)
- No kernel extensions, no Homebrew dependencies, no root required

## Install

Download `PadBridge-arm64.dmg` from [GitHub Releases](https://github.com/Mereithhh/PadBridge/releases/latest) and drag `PadBridge.app` to `/Applications`.

> Note: Release builds are ad-hoc signed (not Apple notarized). On first launch, right-click → Open, or run `xattr -cr /Applications/PadBridge.app`.

### Build from Source

```bash
git clone https://github.com/Mereithhh/PadBridge.git
cd PadBridge
make install
open /Applications/PadBridge.app
```

Create a distributable DMG:

```bash
make dmg
```

## License

MIT © [Mereith](https://wanglu.cv)

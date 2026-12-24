# KeyBeacon

**Know instantly when your hardware USB/KVM switch sends your keyboard to this Mac.**

[中文文档](README_CN.md)

[![Platform](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![License: Non-Commercial + No Claude](https://img.shields.io/badge/License-Non--Commercial%20%2B%20No%20Claude-FF5E3A.svg)](LICENSE)

If you share one keyboard and mouse across multiple computers using a physical USB/KVM switch (like **UGREEN**, Baseus, Anker, or a monitor KVM), macOS stays completely silent when the switch flips. KeyBeacon gives you an Apple-native, visually refined indicator the moment your keyboard arrives — with **zero Input Monitoring or Accessibility permissions required**.

---

## Features

### 3 Built-In Visual Styles + Custom Combinations

Switch between styles anytime from the top-anchored Control Center menu bar panel, or mix and match layers in **Custom** mode:

1. **Dynamic Frosted Pill** — A high-contrast smoked-glass capsule tucked cleanly below the menu bar with a breathing beacon dot. Always visible or auto-hide after a few seconds, positioned notch-safely at top-center, top-left, top-right, or bottom-center.
2. **Edge Glow Border** — A flush, edge-to-edge Metal-accelerated luminous border hugging your physical display bounds (0pt corner match on external monitors). Supports flowing 8-stop rainbow **Aurora** prisms and single-color themes with configurable thickness (`1.5–8.0pt`) and glow spread (`0%–100%`, down to a crisp zero-blur strip). Always click-through (`ignoresMouseEvents = true`).
3. **Center Frosted HUD + Menu Bar Highlight** — An Apple-style translucent HUD card that springs in briefly when your keyboard arrives, paired with a vivid active status dot on the menu bar icon.

### Built for Real Multi-Monitor & Hardware KVM Setups

- **Top-Anchored Control Center Panel**: Native-style `320pt` panel with uniform `30pt` footer buttons, equal-height module tiles, and smooth downward-only expansion that never clips above the menu bar.
- **4-Mode Multi-Monitor Selector**: Instantly switch between **All** displays, fixed **Primary** display, **Active** window screen, or **Select** any specific monitor(s) directly from the menu bar panel or Settings.
- **Smart Auto-Tracking & Media Filtering**: Automatically locks onto the USB device that actually detaches/attaches when you press your switch (ignoring permanently plugged-in receivers and capture cards/audio/video devices with control HID interfaces), plus 1-click device chips right in the panel to pin permanently.
- **One-Click KVM Auto-Detect**: Click *Start Detection* in Settings, press your USB switch away and back once, and KeyBeacon pins the exact keyboard/mouse/receiver.
- **Zero Permissions Needed**: Monitors `IOUSBHostDevice` via `IOKit` matching notifications and inspects child `IOUSBHostInterface` descriptors — no `IOHIDManagerOpen`, no Input Monitoring prompt, no Accessibility prompt.
- **Native Bilingual UI**: Supports **System Default**, **English**, and **Simplified Chinese** (`en` / `zh-Hans` declared in `CFBundleLocalizations`), with instant live switching across the panel, tooltips, and Settings window.
- **Themes & Sound**: 6 curated accent themes (Emerald, Blue, Violet, Amber, Rose, Aurora) + custom color picker, plus optional macOS system sounds.

---

## Requirements

- macOS 14.0 (Sonoma) or later
- Swift 6.0+ / Xcode Command Line Tools (to build from source)

---

## Build & Run

```bash
git clone https://github.com/<your-username>/KeyBeacon.git
cd KeyBeacon

# Run unit tests
./scripts/run-tests.sh

# Build dist/KeyBeacon.app
./scripts/build-app.sh

# Launch the app
open dist/KeyBeacon.app
```

You can also use `make`:

```bash
make test   # Run tests (uses SwiftPM, falls back to swiftc + Swift Testing on CLT-only Macs)
make app    # Build dist/KeyBeacon.app
make dmg    # Package dist/KeyBeacon-1.0.0.dmg
make run    # Build and launch
```

---

## Project Structure

```text
KeyBeacon/
├── Package.swift
├── Sources/
│   ├── KeyBeaconCore/        # Pure models, matching engine, state machine, L10n
│   └── KeyBeaconApp/         # IOKit monitor, overlays, top-anchored panel, settings UI
├── Tests/
│   └── KeyBeaconTests/       # Swift Testing suites (matching, state machine, L10n)
├── scripts/
│   ├── generate-icon.swift   # Pure-Swift macOS squircle AppIcon.icns generator
│   ├── build-app.sh          # Release build + .app bundle + ad-hoc signing
│   ├── run-tests.sh          # SwiftPM / CLT Swift Testing runner
│   └── package-dmg.sh        # Drag-to-Applications DMG packager
└── .github/workflows/
    └── build.yml             # CI test & build workflow
```

---

## License

Licensed under the **[KeyBeacon Non-Commercial + No Claude License (NC-NO-CLAUDE-1.0)](LICENSE)** *(source-available, not OSI-approved open source)*.

- **Personal & non-commercial use**: Free to use, study, modify, and share with attribution.
- **Commercial use**: **Prohibited** without purchasing a paid written Commercial License (contact `<your-email@example.com>`).
- **No Claude / No Anthropic**: **Anthropic, PBC**, **Claude** / **Claude Code**, `ClaudeBot`, and all Anthropic training, fine-tuning, distillation, evaluation, and benchmarking pipelines are explicitly excluded from any rights under this license (with explicit EU DSM Directive Article 4(3) TDM opt-out).

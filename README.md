# KeyBeacon

**Know instantly when your hardware USB/KVM switch sends your keyboard to this Mac.**

[中文文档](README_CN.md)

[![Platform](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-30D158.svg)](LICENSE)

If you share one keyboard and mouse across multiple computers using a physical USB/KVM switch (like **UGREEN**, Baseus, Anker, or a monitor KVM), macOS stays completely silent when the switch flips. KeyBeacon gives you an Apple-native, beautifully crafted visual indicator the moment your keyboard arrives — with **zero Input Monitoring or Accessibility permissions required**.

---

## Features

### 3 Built-In Visual Styles + Custom Combinations

Switch between styles anytime from the menu bar popover, or mix and match layers in **Custom** mode:

1. **Dynamic Frosted Pill** — A sleek floating capsule with native `NSVisualEffectView` translucency, specular rim light, and a gently breathing beacon dot. Always visible or auto-hide after a few seconds, positioned notch-safely at top-center, top-left, top-right, or bottom-center.
2. **Edge Glow Border** — A lightweight, GPU-friendly luminous border around your screen edges with soft tapered ambient glow bands. Never blocks clicks (`ignoresMouseEvents = true`). Supports breathing, static glow, or pulse-on-switch animations across main or all displays.
3. **Center Frosted HUD + Menu Bar Highlight** — An Apple-style translucent HUD card that springs in briefly when your keyboard arrives, paired with a vivid active status dot on the menu bar icon so you can always check focus at a glance.

### Built for Real Hardware KVM Setups

- **One-Click KVM Auto-Detect**: Click *Start*, flip your USB switch away and back once, and KeyBeacon automatically identifies your exact keyboard, mouse, or 2.4G receiver.
- **Smart Zero-Config Default**: Before you even configure a watchlist, KeyBeacon detects non-built-in keyboards, mice, and wireless receivers automatically.
- **Zero Permissions Needed**: Monitors `IOUSBHostDevice` via `IOKit` matching notifications (`kIOMatchedNotification` / `kIOTerminatedNotification`) and inspects child `IOUSBHostInterface` descriptors — no `IOHIDManagerOpen`, no Input Monitoring prompt, no Accessibility prompt.
- **Debounced & Flicker-Free**: Smooth connect/disconnect debouncing handles rapid multi-device USB re-enumeration gracefully.
- **Themes & Sound**: 6 curated accent themes (Emerald, Blue, Violet, Amber, Rose, Aurora) + custom color picker, plus optional macOS system sounds.
- **Bilingual UI**: Automatic English / Simplified Chinese switching (or manual override).
- **Lightweight & Native**: Pure Swift, SwiftUI, AppKit, and IOKit. No Electron, no external dependencies, no network access.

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
swift test

# Build dist/KeyBeacon.app
./scripts/build-app.sh

# Launch the app
open dist/KeyBeacon.app
```

You can also use `make`:

```bash
make test   # Run tests
make app    # Build dist/KeyBeacon.app
make dmg    # Package dist/KeyBeacon-1.0.0.dmg
make run    # Build and launch
```

---

## How It Works

```text
IOKit (IOUSBHostDevice match/terminate)
        │
        ▼
DeviceMatchingEngine  (explicit VID:PID watchlist or smart external input filter)
        │
        ▼
SwitchStateMachine    (debounced initial snapshot / switchedIn / switchedOut)
        │
        ├──▶ DynamicPillView      (notch-safe click-through NSPanel)
        ├──▶ EdgeGlowBorderView   (tapered GPU edge glow NSPanel)
        ├──▶ CenterHUDView        (transient frosted HUD NSPanel)
        ├──▶ MenuBarIconRenderer  (accent status dot when active)
        └──▶ SoundFeedback        (optional macOS system sound)
```

---

## Project Structure

```text
KeyBeacon/
├── Package.swift
├── Sources/
│   ├── KeyBeaconCore/        # Pure models, matching engine, state machine, L10n
│   └── KeyBeaconApp/         # IOKit monitor, overlays, popover, settings UI
├── Tests/
│   └── KeyBeaconTests/       # Unit tests for matching, state machine, settings
├── scripts/
│   ├── generate-icon.swift   # Programmatic macOS squircle AppIcon.icns generator
│   ├── build-app.sh          # Release build + .app bundle + ad-hoc signing
│   └── package-dmg.sh        # Drag-to-Applications DMG packager
└── .github/workflows/
    └── build.yml             # CI test & build workflow
```

---

## License

Released under the [MIT License](LICENSE).

# <img src="Brand/KeyBeacon.svg" width="40" height="40" alt=""> KeyBeacon

**English** | [简体中文](README_CN.md)

**See which computer has your keyboard when you use a hardware USB or KVM switch. Available for macOS and Windows.**

[![Platform](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)](https://www.apple.com/macos/)
[![Arch](https://img.shields.io/badge/Arch-Universal%20(Apple%20Silicon%20%2B%20Intel)-1F6FEB)](https://github.com/zhangzexin/KeyBeacon/releases/latest)
[![Windows](https://github.com/zhangzexin/KeyBeacon/actions/workflows/windows.yml/badge.svg)](https://github.com/zhangzexin/KeyBeacon/actions/workflows/windows.yml)
[![macOS Build](https://github.com/zhangzexin/KeyBeacon/actions/workflows/build.yml/badge.svg)](https://github.com/zhangzexin/KeyBeacon/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/zhangzexin/KeyBeacon?label=Release&color=30D158)](https://github.com/zhangzexin/KeyBeacon/releases/latest)
[![License: KSC-AI-1.0](https://img.shields.io/badge/License-KSC--AI--1.0%20(Paid%20%7C%20Viral%20AI%20%7C%20No%20Claude)-FF375F.svg)](LICENSE)

| Platform | Download | First launch |
|---|---|---|
| **Windows 11 x64** · 0.1.2 preview | [**Portable ZIP**](https://github.com/zhangzexin/KeyBeacon/releases/download/windows-v0.1.2/KeyBeacon-Windows-x64.zip) · [SHA-256](https://github.com/zhangzexin/KeyBeacon/releases/download/windows-v0.1.2/KeyBeacon-Windows-x64.zip.sha256) | Extract and run `KeyBeacon.exe`, then select a keyboard in the system tray. [Windows guide](Windows/README_EN.md) |
| **macOS 14+** · Apple Silicon and Intel | [**DMG or ZIP**](https://github.com/zhangzexin/KeyBeacon/releases/latest) | Drag `KeyBeacon.app` into Applications and open it from the menu bar. |

Each app runs independently. To see an indicator on both computers, run the matching app on each one. No network pairing is required. Your switch must disconnect and reconnect a USB device when changing hosts.

### Windows quick start

1. Extract the ZIP above. The preview is unsigned and has a separate SHA-256 checksum. You do not need Rust, extra drivers or the Mac app.
2. With the keyboard connected to Windows, right-click the tray keyboard icon. Look in the hidden icons area if necessary. Choose **识别切换器** (detect switch), switch away and back within 15 seconds, then reopen the menu and select the keyboard marked ★. You can also select a connected keyboard directly.
3. Left-click for the panel and choose a pill, edge glow, HUD or a custom combination. Right-click for all settings. Fullscreen windows pause effects on every monitor by default. For windowed games use **游戏与性能 → 仅托盘** (tray only).
4. To start KeyBeacon when you sign in, right-click the tray icon and check **开机自动启动**. This is off by default and applies only to your Windows account.

The Windows preview has a Simplified Chinese interface and tracks one physical USB device. It prefers a low-power GPU, supports integrated graphics and can draw borders in software. The demo and screenshots below show the macOS app.

<p align="center">
  <img src="assets/demo.gif" alt="KeyBeacon Live Demo" width="760" />
  <br />
  <sub><em>Real macOS 1080p dual-monitor capture showcasing all 3 visual styles, theme switching, downward-expanding <code>Select</code> panel, and live cursor-following (<code>Active</code>) border jumping across displays (isolated clean desktops, zero personal data).</em></sub>
</p>

---

## KeyBeacon for macOS

If you share **one keyboard and mouse across multiple computers** using a physical **USB / KVM switch** (such as **UGREEN**, Baseus, Anker, or a monitor's built-in KVM), macOS gives **zero audio or visual feedback** when the keyboard is routed onto or off your Mac.

In multi-monitor setups, it's frustratingly common to look at your Mac's screen, start typing, and realize your keystrokes went to another PC—or forget which machine currently owns the keyboard two minutes later.

**KeyBeacon solves this cleanly:**
- **Peripheral-vision clarity**: Instead of a fleeting notification banner that disappears after 3 seconds, KeyBeacon keeps a subtle, unmistakable visual cue on your Mac while the keyboard is connected—and automatically fades it away the instant you switch out.
- **Built for real hardware switches**: Each app detects local USB changes, even when the computers are on separate networks.
- **Zero privacy permissions**: Watches `IOUSBHostDevice` attach/detach notifications via native `IOKit` only. Never calls `IOHIDManagerOpen`, never reads keystrokes, and requires **no Input Monitoring or Accessibility permission prompts**.

---

## macOS visual styles and control panel

Switch effortlessly between **3 built-in styles**—or combine layers freely in **Custom** mode.

### Style A · Dynamic Frosted Pill
A high-contrast smoked-glass capsule tucked cleanly below the menu bar (notch-safe), with a gently breathing beacon dot and optional device label. Persistent or auto-hide, configurable across 4 screen corners/positions.

![Dynamic Frosted Pill](assets/style-pill.png)

### Style B · Flush Aurora Edge Glow Border
A Metal-accelerated luminous border hugging the exact physical screen edge (`0pt` bezel fit on external monitors, `12pt` corner match on notch displays). Features a live-rotating 8-stop **Aurora** prism and 5 single-color themes, `1.5–8.0pt` thickness, and `0%–100%` glow spread (set to `0%` for a pure razor-thin zero-blur line). Always **100% click-through** (`ignoresMouseEvents = true`).

![Flush Aurora Edge Glow Border](assets/style-border.png)

### Style C · Center Frosted HUD + Menu Bar Dot
An Apple-style frosted HUD card that springs in briefly when your keyboard arrives, paired with a vivid status dot on the menu bar keyboard icon for constant glanceable confirmation.

![Center Frosted HUD](assets/style-hud.png)

### Top-Anchored Control Center Panel
Designed to match modern macOS Control Center proportions (`320pt` wide, uniform `30pt` footer action buttons, equal-height 2-column device & display grids). Strictly anchored below the menu bar so it expands **downward only** and never clips off the top of the screen.

<p align="center">
  <img src="assets/menubar-panel.png" alt="KeyBeacon Control Center Panel" width="380" />
</p>

> *Note: Preview images above are high-DPI programmatic mockups generated by [`scripts/render-screenshots.swift`](scripts/render-screenshots.swift) to accurately depict KeyBeacon's UI and overlay styles.*

---

## macOS features

- **3 Visual Styles + Custom Combinations**: Mix Dynamic Pill, Edge Glow Border, Center HUD, and Menu Bar Highlight in any combination.
- **4-Mode Multi-Monitor Control**: Choose **All** displays, fixed **Primary** display (`NSScreen.screens.first`), cursor-following **Active** screen, or **Select** any specific monitor(s) directly from the panel.
- **Smart Auto-Tracking & Media Filtering**: When no watchlist is pinned yet, pressing your switch once automatically tracks the USB device that actually detached/attached—ignoring permanently plugged-in receivers and capture cards/audio/video devices with control HID interfaces. Pin any device permanently in one click.
- **One-Click KVM Auto-Detect Wizard**: Click *Start Detection* in Settings, flip your switch away and back once, and lock onto your exact keyboard/mouse/receiver.
- **Bulletproof Detection**: `IONotificationPort` on `.commonModes`, descriptor settle re-scan, and a lightweight 1.5s registry-ID reconcile loop to survive hub re-enumeration and sleep/wake.
- **Native Bilingual UI**: Supports **System Default**, **English**, and **Simplified Chinese** (`en` / `zh-Hans` declared in `CFBundleLocalizations`), with instant live switching across the panel, tooltips, and Settings window.
- **6 Curated Themes + Custom Color + Sounds**: Emerald, Blue, Violet, Amber, Rose, animated Aurora prism, custom hex picker, and optional macOS system sounds.

---

## Install the macOS app

> **Free forever. Support if you'd like.** KeyBeacon will always be free on GitHub for personal, non-commercial use. If it makes switching between your computers a little easier, consider buying a copy on the Mac App Store once it's available. Every purchase helps me maintain KeyBeacon and build future improvements. Whether you choose to buy a copy or use the free version, thank you for being here!

Grab the latest **Universal Binary (Apple Silicon + Intel)** built automatically by GitHub Actions:

### Option 1 · Homebrew (Recommended)
```bash
brew install --cask --no-quarantine zhangzexin/tap/keybeacon
```

### Option 2 · Direct Download (DMG / ZIP)
1. Download **`KeyBeacon-<version>.dmg`** (or **`KeyBeacon-<version>-macOS.zip`**) from **[GitHub Releases](https://github.com/zhangzexin/KeyBeacon/releases/latest)**.
2. Open the `.dmg` and drag **KeyBeacon.app** into **Applications**.
3. **First launch (ad-hoc signed build)**: Because KeyBeacon is distributed without a paid Apple Developer notarization certificate, macOS Gatekeeper may show a warning on first launch. Run this once in Terminal (or right-click → **Open** in Finder):
   ```bash
   xattr -cr /Applications/KeyBeacon.app
   open /Applications/KeyBeacon.app
   ```

> CI artifacts for the latest commit on `main` are also available on the **[Actions](https://github.com/zhangzexin/KeyBeacon/actions/workflows/build.yml)** tab.

---

## Build from source

For Windows, see the [Rust build and packaging instructions](Windows/README_EN.md).

### macOS

Requires **macOS 14.0+** and **Swift 6.0+** (Xcode or Command Line Tools).

```bash
git clone https://github.com/zhangzexin/KeyBeacon.git
cd KeyBeacon

# Run unit tests (16 Swift Testing checks)
./scripts/run-tests.sh

# Build dist/KeyBeacon.app
./scripts/build-app.sh

# Package dist/KeyBeacon-1.0.1.dmg
./scripts/package-dmg.sh

# Launch
open dist/KeyBeacon.app
```

For a Universal Binary on machines with full Xcode / CI:
```bash
BUILD_UNIVERSAL=1 ./scripts/build-app.sh
```

### Shared app icon

Both apps use [the same SVG](Brand/KeyBeacon.svg). To update the artwork, run `node scripts/export-icons.mjs` with Node.js and sharp, then commit the resulting `Brand/KeyBeacon.iconset` and `Windows/assets/KeyBeacon.ico` together. Normal builds use these checked-in files and require no Node.js installation.

---

## Project Structure

```text
KeyBeacon/
├── Package.swift
├── LICENSE                         # KSC-AI-1.0 full license text
├── NOTICE                          # Machine-readable license & AI propagation notice
├── Brand/                          # Shared SVG and macOS iconset
├── assets/                         # High-DPI showcase screenshots & demo GIF
├── Sources/
│   ├── KeyBeaconCore/              # Pure models, matching engine, state machine, L10n
│   └── KeyBeaconApp/               # IOKit monitor, overlays, top-anchored panel, settings UI
├── Windows/                        # Rust client, Windows guides and ZIP packaging
├── Tests/
│   └── KeyBeaconTests/             # Swift Testing suites (matching, state machine, L10n)
├── scripts/
│   ├── export-icons.mjs            # Generate the macOS iconset and Windows ICO
│   ├── render-screenshots.swift    # Programmatic Retina showcase asset generator
│   ├── render-demo-video.swift     # Studio-clean 30fps live-motion demo MP4/GIF renderer
│   ├── build-app.sh                # Release / Universal build + .app bundle + signing
│   ├── run-tests.sh                # SwiftPM / CLT Swift Testing runner
│   └── package-dmg.sh              # Drag-to-Applications DMG packager
└── .github/workflows/
    ├── build.yml                   # CI test + Universal DMG/ZIP artifact build
    ├── release.yml                 # macOS releases from v* tags
    └── windows.yml                 # Windows CI and portable previews from windows-v* tags
```

---

## License (`KSC-AI-1.0`)

Licensed under the **[KeyBeacon Strict Copyleft Commercial & AI-Propagation License (`KSC-AI-1.0`)](LICENSE)** (see also [NOTICE](NOTICE)) — *proprietary source-available software, NOT OSI-approved open source*.

- **Personal viewing, local build & running only**: Free solely for an individual to inspect source locally, clone/compile unmodified personal builds, and run official builds on personal non-commercial devices. (GitHub hosting/display permitted solely per GitHub ToS; forks grant no redistribution or commercial rights.)
- **Paid license required**: **Copying/redistribution**, **secondary development / derivative works**, and **any commercial use** require a **prior paid written license** from the Copyright Holder (`wcjzzx@gmail.com`).
- **Viral copyleft & AI propagation**: Any derivative, port, imitation, clone, or AI-searched / retrieved (RAG) / learned / generated output derived from this Software MUST inherit and propagate **`KSC-AI-1.0`** verbatim, disclose original attribution, and obtain a paid license prior to copying, secondary development, or commercial use (with explicit EU DSM Directive Art. 4(3) TDM opt-out). This does not authorize unpermitted derivatives.
- **No Claude / No Anthropic**: **ZERO rights** are granted to **Anthropic, PBC**, its affiliates, employees, crawlers (`ClaudeBot`, `anthropic-ai`, `Claude-Web`), **Claude** / **Claude Code**, or any associated training/evaluation pipelines.

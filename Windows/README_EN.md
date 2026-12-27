# KeyBeacon for Windows · 0.1.2 preview

**English** | [简体中文](README.md) · [Download the Windows x64 ZIP](https://github.com/zhangzexin/KeyBeacon/releases/download/windows-v0.1.2/KeyBeacon-Windows-x64.zip) · [SHA-256](https://github.com/zhangzexin/KeyBeacon/releases/download/windows-v0.1.2/KeyBeacon-Windows-x64.zip.sha256)

KeyBeacon shows when a physical USB or KVM switch routes your keyboard to this computer. It runs on Windows 11 x64 as a regular user. No driver, Rust installation, network connection or Mac companion is required to use the app. The interface is currently in Simplified Chinese.

The executable and its shortcuts show a green beacon above a keyboard. The tray icon changes with keyboard status. If a desktop shortcut still shows the previous icon after an update, refresh the desktop with F5. If the shortcut uses a custom icon, select the current `KeyBeacon.exe` under **Properties → Change Icon**.

## Start here

1. Download the ZIP and the separate checksum. This preview is unsigned. In PowerShell, run `Get-FileHash .\KeyBeacon-Windows-x64.zip -Algorithm SHA256` in your download folder and compare the hash with the first field of the checksum file. If they differ, discard the download.
2. Extract the ZIP to a folder you can keep. Run **KeyBeacon.exe**. On a normal desktop the panel opens automatically until settings have been saved. Look for a keyboard in the notification area, including hidden icons. Left-click for the panel or right-click for the complete menu.
3. Connect the keyboard to this PC. Select it directly, or choose **识别切换器** (detect switch), switch away and back within 15 seconds, then reopen the menu and select the keyboard marked ★. **Only the pinned device controls the indicator.** Use **取消固定设备** to clear it. Reopening the app previews the selected style for about three seconds.
4. Choose a style and display. The panel shows up to two devices, prioritizing the pinned device and detected candidates. The right-click menu lists all connected USB keyboards and mice.

| Control | What it does |
|---|---|
| 顶部胶囊 / 贴边流光 / 居中 HUD | Persistent top pill, glowing screen border, or a brief centered card on connection |
| 自由组合 | Combine the pill, border, HUD and tray highlight |
| 主题色 / 极光 | Pick an accent or the animated Aurora gradient |
| 显示器 | Select primary, all, cursor-following, or one fixed display |
| 系统毛玻璃 | Live compositor blur. An opaque panel is used if transparency is disabled, high contrast is enabled or the effect is unavailable |
| 软件绘制边框 | Draw borders on the CPU if graphics compatibility is an issue |
| 退出 KeyBeacon | Quit and remove the indicators |

## Games and performance

**游戏与性能** opens three modes. Fullscreen detection uses the foreground window's client area. It does not identify game processes, inject into games or change their settings.

- **全屏时暂停所有屏幕的特效** (default) hides overlays on every display and releases their graphics resources when a foreground window covers a monitor. A fullscreen video or presentation also qualifies. The tray and USB detection stay active. While paused, the app checks the foreground about every 750 ms. A transition can briefly show a border.
- **仅托盘** keeps only the tray icon, disables previews and stops the animation and fullscreen timers. Use it before a competitive match, a benchmark or a windowed game when you want no overlays.
- **始终显示** keeps rendering where possible, with additional GPU or CPU cost. Secure desktops and exclusive fullscreen surfaces may hide the indicators.

Direct3D 11 prefers a low-power adapter, including integrated graphics. Borders use four narrow strips per display and fall back to software rendering. A dedicated GPU is optional. Performance depends on the driver, resolution and display configuration. The app cannot guarantee a particular frame rate.

## Device support and privacy

The switch must remove and restore a USB device on each host. An emulated KVM that keeps the same device present on both hosts cannot signal the active computer this way. Bluetooth, I²C and PS/2 keyboards are outside this preview. A USB wireless receiver can work if the receiver itself moves between hosts. Pin the device again after changing ports if Windows assigns a new instance ID.

The app monitors physical USB presence, including the parent of a composite device. It can light up before the keyboard driver is ready and may remain active if only a child interface goes offline. It never captures keystrokes. Settings in `%LOCALAPPDATA%\KeyBeacon\prototype.json` include the selected Windows device instance ID. Keep this file private.

To update, quit from the tray and replace the extracted files. Before removing the app, turn off launch at sign-in, then quit and delete the extracted folder and any shortcut you created. Delete the settings and any diagnostic files separately if you do not want to keep them.

## Launch at sign-in

Right-click the tray icon or select **设置** in the panel, then check **开机自动启动**. It is off by default. The app starts in the tray the next time you sign in to this Windows account. No administrator access is needed. Unchecking the option leaves the current session running.

The check mark indicates a matching `KeyBeacon.lnk` in your Startup folder. Updating in place keeps the shortcut. Before moving the app, turn the option off and re-enable it from the new location. If the name is already in use, press Win + R and enter `shell:startup` to inspect the target. KeyBeacon leaves unrelated shortcuts alone.

If the option is checked but the app does not start at sign-in, check **Settings → Apps → Startup** in Windows. KeyBeacon respects system restrictions.

## Build and verify

From the repository's `Windows` directory, use Rust stable for x64 MSVC with the Visual Studio C++ build tools and Windows SDK.

```powershell
cargo test --locked
cargo build --release --locked
.\target\release\keybeacon.exe --preview
```

Run `pwsh -File .\package.ps1` with PowerShell 7 to build the portable ZIP and checksum in `target\package`. The script runs tests, builds with the static MSVC runtime and runs the extracted binary with `--check`. This checks the embedded app icon and compiles both shaders without displaying UI or monitoring USB. Exit code 0 indicates success.

Run interactive diagnostics only on an idle desktop. **--diagnose** opens sample overlays, writes `diagnostic.txt`, `sample.bmp` and `panel.bmp` to the settings directory, and exits. The sample images use generated content. **--diagnose --benchmark** simulates fullscreen detection and resume. **--diagnose --glass** checks compositor blur. **--trial** enables local switch counters and timing files for that session. Review diagnostic output before sharing it.

The x64 MSVC build embeds ten icon sizes from 16 to 256 pixels in `KeyBeacon.exe`. Shortcuts need no separate icon file. After editing the [shared SVG](../Brand/KeyBeacon.svg), maintainers can run `node scripts/export-icons.mjs` at the repository root with Node.js and sharp to regenerate both platforms’ icons. Regular builds use the checked-in ICO directly.

[Windows Actions](https://github.com/zhangzexin/KeyBeacon/actions/workflows/windows.yml) tests relevant pull requests and pushes to main. Manual runs produce artifacts only. A pushed `windows-v<version>` tag matching `Cargo.toml` publishes a separate Windows prerelease. The macOS stable release stays independent.

The repository's [LICENSE](https://github.com/zhangzexin/KeyBeacon/blob/main/LICENSE) and [NOTICE](https://github.com/zhangzexin/KeyBeacon/blob/main/NOTICE) are included in the portable ZIP. Third-party license files are under `third-party` in the ZIP.

# KeyBeacon

**一眼看清绿联 / 硬件 USB 切换器的键鼠当前切到了哪台 Mac。**

[English README](README.md)

[![Platform](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-30D158.svg)](LICENSE)

如果你用一套键鼠配合绿联（UGREEN）等硬件 USB/KVM 切换器在多台电脑之间来回切换，macOS 原生既没有插拔提示音，也没有任何状态指示，经常打字时才发现切错了机器。

**KeyBeacon** 是一个极简、原生苹果质感的 macOS 菜单栏小工具：**零权限弹窗、零第三方依赖、纯 Swift + SwiftUI + AppKit + IOKit 打造**。

---

## 核心功能

### 3 种内置高颜值样式 + 自由组合

在菜单栏面板里一键切换，随时实时预览：

1. **顶部毛玻璃胶囊（Dynamic Pill）**：原生 `NSVisualEffectView` 毛玻璃材质 + 细微高光描边 + 呼吸状态灯，自动避开刘海屏，可选常驻或几秒后自动隐藏，支持顶部居中 / 左上 / 右上 / 底部居中。
2. **屏幕柔光边框（Edge Glow Border）**：四边渐隐柔光 + 极细屏幕圆角灯带，**完全鼠标穿透不挡点击**。支持呼吸 / 常亮 / 切换瞬间脉冲三种动画，可仅主屏或覆盖全部显示器。
3. **居中毛玻璃 HUD + 菜单栏高亮（Center HUD）**：切换瞬间弹出苹果原生质感的居中毛玻璃卡片（类似系统音量 HUD），平时通过菜单栏图标上的彩色状态点一眼确认焦点是否在本机。
4. **自由组合（Custom）**：可以把胶囊、边框、HUD、菜单栏高亮任意叠加使用。

### 专为硬件切换器设计

- **一键识别切换器**：点击「开始识别」，按一次你的绿联切换器切走再切回，软件自动识别并锁定你的键鼠 / 2.4G 接收器。
- **开箱即用**：未手动添加设备时，自动监测所有非苹果内置的外接键盘、鼠标和无线接收器。
- **零系统权限弹窗**：基于 `IOKit` 的 `IOUSBHostDevice` 插拔通知与接口描述符识别设备，**不需要**申请「输入监控」或「辅助功能」权限。
- **防抖顺滑**：针对切换器同时重枚举多个 USB 设备的场景内置防抖状态机，切换过程干净不闪烁。
- **主题与音效**：内置 6 套配色主题（翠绿 / 极光蓝 / 暮紫 / 琥珀 / 玫红 / 极光渐变）+ 自定义颜色，可选系统提示音。
- **双语界面**：自动跟随系统语言（简体中文 / English），也可手动切换。

---

## 环境要求

- macOS 14.0 (Sonoma) 及以上
- 编译源码需要 Swift 6.0+（安装 Xcode Command Line Tools 即可：`xcode-select --install`）

---

## 编译与运行

```bash
git clone https://github.com/<your-username>/KeyBeacon.git
cd KeyBeacon

# 运行单元测试
swift test

# 编译并打包 dist/KeyBeacon.app
./scripts/build-app.sh

# 启动应用
open dist/KeyBeacon.app
```

也可以使用 `make`：

```bash
make test   # 运行测试
make app    # 生成 dist/KeyBeacon.app
make dmg    # 打包 dist/KeyBeacon-1.0.0.dmg
make run    # 编译并直接启动
```

---

## 使用小贴士

1. 启动后，点击顶部菜单栏的键盘小图标打开控制面板。
2. 直接点击 **顶部胶囊 / 柔光边框 / 居中 HUD** 卡片即可即时切换并自动触发预览动画。
3. 建议打开「设置 → 设备监听」，使用 **一键识别切换器** 绑定你的绿联键鼠，避免其他 USB 设备（如手机、拓展坞）误触发。
4. 开源分享前，只需把项目 `git push` 到你的 GitHub 仓库，GitHub Actions（`.github/workflows/build.yml`）会自动跑测试并构建 macOS `.app` 产物。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

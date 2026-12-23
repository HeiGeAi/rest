<h1 align="center">休息休息 · XiuXiXiuXi</h1>
<p align="center"><strong>Mimi walks to the center of your Mac screen when it’s time to stretch.</strong></p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-30485D.svg">
  <img alt="Apple silicon arm64" src="https://img.shields.io/badge/Apple_silicon-arm64-17705B.svg">
  <a href="LICENSE"><img alt="MITNC-1.0" src="https://img.shields.io/badge/license-MITNC--1.0-9E522D.svg"></a>
</p>

<p align="center">
  <a href="https://github.com/HeiGeAi/XiaoXie/releases/download/v5.6.2/XiuXiXiuXi-5.6.2-arm64.dmg"><b>Download 5.6.2 for Mac</b></a> ·
  <a href="https://github.com/HeiGeAi/XiaoXie/releases/tag/v5.6.2">ZIP and checksums</a> ·
  <a href="README.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/images/mimi.gif" width="600" alt="Mimi walks to the center and raises a paw to suggest a break">
  <br><sub>10-second preview. The desktop, tasks and account data are simulated.</sub>
</p>

**休息休息** (XiuXiXiuXi) is a native macOS menu bar app. While you work, Mimi roams your desktop and occasionally settles down for a nap. When a break is due, she waits for a pause in your typing. You can just step away and check your break count when you return.

## Install

> **Upgrading from XiaoXie** · Starting with 5.6.2, the app has a new name, **休息休息**. Quit **小歇** from the menu bar before opening the new app. Both use the same data folder, so your settings, breaks, desktop position and game progress carry over. Please run only one copy at a time.

1. Use an **Apple silicon Mac running macOS 14 or later**. The interface is in Simplified Chinese. Open the DMG and drag **休息休息** into **Applications**. For the ZIP, extract it first.
2. Launch **休息休息**. Click the leaf or elapsed minutes in your menu bar. The app has no Dock icon.
3. Choose **设置 → 休息提醒 → 右上角浮卡 → 预览** for a 10-second preview. Mimi returns to her original spot without adding a break.

The binaries are ad hoc signed and have not been notarized by Apple. macOS may warn you on first launch. Check the download source and compare the output of `shasum -a 256 XiuXiXiuXi-5.6.2-arm64.dmg` with the matching entry in `SHA256SUMS.txt`. Substitute the ZIP filename if needed. See [Apple’s guide](https://support.apple.com/en-us/102445) or build from source below.

## Meet Mimi

<p align="center">
  <img width="30%" src="docs/images/today.png" alt="Mimi’s room and break progress">
  <img width="30%" src="docs/images/pond-net.png" alt="Draw a loop around the fish">
  <img width="30%" src="docs/images/insights.png" alt="Weekly break history">
</p>

- Drag Mimi to any height or across displays. Right-click to pin her in place (**固定在这里**) or let her roam (**从这里散步**). If click-through is on, right-click the menu bar icon and choose **恢复桌面拖动**.
- Move the pointer near her face. In her room, rub her ears, toss the yarn ball or offer her a fish.
- Click the fishbowl to play. Draw a loop around fish and release. Avoid the purple pufferfish. The 24-second clock starts on your first catch. The first round is free. A two-minute hands-off guided break earns a round, with room for one at a time.

## Take a break

The default is 45 minutes of activity, a two-minute break and six breaks per day. When the reminder starts, Mimi walks to the display containing the pointer. She stays after the floating card closes. Drag her aside to keep the center clear. Reduce Motion makes her appear directly at the destination.

After a regular reminder, roughly 105 seconds of inactivity can count as a break. Watching a video or reading can look like a break too. The app estimates time away from the keyboard and cannot tell whether you stood up.

Press **⌃⌥R** to start or stop a break and **⌃⌥F** to toggle one hour of quiet time. **设置 → 通用** controls shortcuts and automatic quiet mode for meetings, microphone activity and full-screen work. The timer also works with Mimi turned off.

## Optional integrations

**All integrations start off on a fresh install.** Previously saved preferences are retained.

<img src="docs/images/desktop-balance.png" width="220" align="right" alt="Sample Orca usage data">

- **AI 联动** connects to a running local Orca or DSH-pet instance. You can also reveal the bundled [Mimi pet pack](Assets/咪咪.codex-pet/) in Finder for import into Orca.
- **余额** requires the Orca connection. Show usage in the menu only (**仅菜单**) or above Mimi too (**咪咪和菜单**). Hover over her label for details. Orca may refresh readings over the network.
- **休息提醒 → Agent 运行时趁空提醒** independently checks recent local session file timestamps and task markers at the end of supported logs to suggest an earlier break.

<br clear="right">

Break history and preferences live in `~/Library/Application Support/local.blake.XiaoXie/`. The app does not save pointer trails, typed text, recordings, chat transcripts or account balances. See [data and privacy](docs/PRIVACY.md#data-and-privacy).

## Build from source

Use Xcode or Command Line Tools with a matching macOS SDK on an Apple silicon Mac. The project uses Swift, SwiftUI and AppKit and has no third-party Swift dependencies.

~~~sh
git clone https://github.com/HeiGeAi/XiaoXie.git
cd XiaoXie
./build.sh
open "build/休息休息.app"
~~~

For a second build use a fresh path such as `./build.sh build-next`. Set `SDKROOT` to select a specific macOS SDK. See the [contributor guide](AGENTS.md) for testing, packaging and previews, and the [changelog](CHANGELOG.md) for release history.

## License

[MIT + NO CLAUDE (MITNC-1.0)](LICENSE) includes an exclusion for Anthropic and other defined parties. Read the full terms, including the notice and redistribution requirements.

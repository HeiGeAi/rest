# 版本记录

## 5.6.2 · 2026-12-23

- “小歇”改名为“休息休息”。同步更新菜单栏、面板、辅助功能标签、安装包和咪咪的宠物包说明。
- 旧版与新版共用应用标识、本地记录和咪咪宠物标识。升级前退出旧版，无需迁移数据。GitHub 仓库已更名为 [HeiGeAi/rest](https://github.com/HeiGeAi/rest)，历史版本仍可下载。

### English

The app is now called 休息休息 (XiuXiXiuXi). Quit the old copy before opening the new one. The bundle ID, data folder and pet ID are unchanged. The GitHub repository is now [HeiGeAi/rest](https://github.com/HeiGeAi/rest). Previous releases are still available.

## 5.6.1 · 2026-12-23

小歇首次公开发布，支持 Apple 芯片 Mac 和 macOS 14 及以上版本。

- 咪咪可以在桌面散步、打盹和跨屏拖动。起身提醒时会走到当前屏幕中央。浮卡关闭后她还在，拖到一旁后这轮不再回到中央。
- 从菜单栏进入小窝、七天洞察和咪咪捞月。可选连接本机 Orca 与 DSH-pet，显示任务状态及 Orca 余额。
- 提高连续使用目标后，撤销已经不适用的提醒，防止多记一次休息。正在进行的手动休息保留。
- 修复系统日期回退时当天已有记录可能丢失的问题。保护更高版本的本地文件，纠正越界的提示序号。
- 账户归属有冲突时隐藏相应用量，避免把上一账户的额度显示给新账户。新安装默认关闭 AI 联动、趁空提醒和余额。
- 编译脚本优先使用当前工具链配套的 SDK。提供 DMG、ZIP 和 SHA-256 校验文件。

### English

First public release for Apple silicon Macs running macOS 14 or later. Includes the desktop pet, center-screen reminders, a seven-day view, a fishing game and optional Orca and DSH-pet integrations.

This patch clears obsolete reminders without cancelling guided breaks, preserves earlier daily records when the date moves back, protects newer files and rejects conflicting account readings. Integrations are opt-in on a new install. Build scripts prefer the selected toolchain’s SDK.

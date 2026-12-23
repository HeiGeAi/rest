<h1 align="center">休息休息</h1>
<p align="center"><strong>坐久了，咪咪陪你起来走走。</strong></p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-30485D.svg">
  <img alt="Apple silicon arm64" src="https://img.shields.io/badge/Apple_silicon-arm64-17705B.svg">
  <a href="LICENSE"><img alt="MITNC-1.0" src="https://img.shields.io/badge/license-MITNC--1.0-9E522D.svg"></a>
</p>

<p align="center">
  <a href="https://github.com/HeiGeAi/XiaoXie/releases/download/v5.6.2/XiuXiXiuXi-5.6.2-arm64.dmg"><b>下载 Mac 版 5.6.2</b></a> ·
  <a href="https://github.com/HeiGeAi/XiaoXie/releases/tag/v5.6.2">ZIP 与校验文件</a> ·
  <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/images/mimi.gif" width="600" alt="咪咪从桌边走到中央，举起爪子提醒你走走">
  <br><sub>10 秒提醒预览。桌面背景、任务和统计数据均为演示内容。</sub>
</p>

**休息休息** 是一款 Mac 菜单栏久坐提醒工具。你打字时，橘猫咪咪在桌边散步，困了就趴下睡一会儿。到了休息时间，她会等你停下手里的活，走到屏幕中央朝你招招爪。你可以直接起身，回来时再看今天休息了几次。

[安装](#安装) · [和咪咪玩](#和咪咪玩) · [休息怎么算](#休息怎么算) · [连接工具](#连接工具) · [从源码构建](#从源码构建) · [版本记录](CHANGELOG.md)

## 安装

> **从旧版升级**　5.6.2 起，“小歇”改名为“休息休息”。先从菜单栏退出旧版，再打开新版。两者使用同一份本地记录，设置、咪咪的落点和游戏进度都能接续。无需迁移文件，请勿同时运行两个版本。

1. 使用搭载 **Apple 芯片、macOS 14 或更新版本** 的 Mac。界面为简体中文。下载上面的 DMG，打开后把 **休息休息** 拖到 **Applications**。使用 ZIP 时，先解压再拖入应用程序文件夹。
2. 启动 **休息休息**，点击屏幕右上角的叶子或分钟数。应用没有 Dock 图标。
3. 想马上看到咪咪走来，打开 **设置 → 休息提醒**，点 **右上角浮卡** 旁的 **预览**。10 秒后她会回到原处，这次预览不计入休息。

发行包使用本机临时签名，未经 Apple 公证。首次打开时 macOS 可能提示无法验证开发者。请核对下载来源和校验值，参阅 [Apple 的说明](https://support.apple.com/zh-cn/102445)。也可以直接[从源码构建](#从源码构建)。

<details>
<summary>核对下载文件</summary>

在下载所在目录执行与你选的安装包对应的命令，把结果与同一版本 `SHA256SUMS.txt` 中的同名行核对。

~~~sh
shasum -a 256 XiuXiXiuXi-5.6.2-arm64.dmg
shasum -a 256 XiuXiXiuXi-5.6.2-arm64.zip
~~~

</details>

## 和咪咪玩

<p align="center">
  <img width="30%" src="docs/images/today.png" alt="小窝和今日休息进度">
  <img width="30%" src="docs/images/pond-net.png" alt="在月光下画网捞鱼">
  <img width="30%" src="docs/images/insights.png" alt="洞察中的最近七日休息记录">
</p>

- **放到顺手的位置。** 按住咪咪的脸或身体就能拖，跨屏也行。右键选 **固定在这里** 或 **从这里散步**。开启点击穿透后，右键菜单栏图标选 **恢复桌面拖动**。
- **和她打个招呼。** 把鼠标移近，看她转头和慢慢眨眼。在小窝里摸摸耳朵、拨毛线球，或者把小鱼送到她嘴边。
- **玩一局咪咪捞月。** 点小窝的鱼缸，按住鼠标圈住鱼群，松手收网。避开紫色刺豚。捞到第一条鱼才开始 24 秒倒计时。首局免费，之后手动休息满两分钟可获得一次机会，最多保留一次。

## 休息怎么算

| 场景 | 提醒方式 |
| --- | --- |
| 平时工作 | 默认连续使用 45 分钟，休息 2 分钟，每天目标 6 次。可调提醒强度和收工时间。 |
| 咪咪走来 | 提醒以开始时指针所在的屏幕为准。浮卡收起后她还在。挡住工作时可拖走，这轮她会留在你选的位置。 |
| 离开电脑 | 常规提醒后连续离手约 105 秒可自动记一次。手动计时期间持续操作会结束休息。 |
| 正在开会 | 智能免打扰会尝试识别全屏、会议和收音。需要确保安静时，用 ⌃⌥F 主动专注一小时，再按一次退出。 |
| 想自己决定 | ⌃⌥R 开始或结束休息。在 **设置 → 通用** 可关闭快捷键。关闭咪咪陪伴也能使用计时器。 |

空闲和锁屏只能用来估算休息。看视频或读长文也可能被计入。系统启用减少动态效果时，咪咪会直接出现在提醒位置。

## 连接工具

**新安装默认关闭以下联动。** 基本提醒、桌面互动和小游戏都能独立使用。已有设置会保留。

<img src="docs/images/desktop-balance.png" width="220" align="right" alt="Orca 余额浮卡，全部为示例数字">

- **AI 联动** 可连接正在本机运行的 Orca，或读取本机 DSH-pet 的任务状态。这里也能在访达显示[咪咪宠物包](Assets/咪咪.codex-pet/)，供 Orca 导入。
- **余额** 需要先连接 Orca。可选 **仅菜单** 或 **咪咪和菜单**。悬停在头顶的提示条上看明细。演示图使用模拟账户。Orca 可能联网更新用量。
- **休息提醒 → Agent 运行时趁空提醒** 是独立开关。开启后会检查近期本机会话文件，用文件时间和日志末尾的任务标记判断工作间隙。

<br clear="right">

休息记录与偏好存放在 `~/Library/Application Support/local.blake.XiaoXie/`。在 **设置 → 通用** 可打开该目录。应用不保存按键内容、鼠标轨迹、对话、录音或账户余额。详见[数据与隐私](docs/PRIVACY.md)。

## 从源码构建

需要 Apple 芯片 Mac 和带 macOS SDK 的 Xcode 或命令行工具。使用原生 Swift、SwiftUI 和 AppKit，无需安装第三方 Swift 包。

~~~sh
git clone https://github.com/HeiGeAi/XiaoXie.git
cd XiaoXie
./build.sh
open "build/休息休息.app"
~~~

构建脚本保护已有成品。再次构建时指定新目录，例如 `./build.sh build-next`。如有多个 SDK，可将 `SDKROOT` 指向与编译器配套的 macOS SDK。开发与验收步骤见[贡献说明](AGENTS.md)。

## 许可

本项目使用 **[MIT + NO CLAUDE（MITNC-1.0）](LICENSE)**，含针对 Anthropic 等特定主体的排除条款。使用、修改和分发前，请阅读完整许可，保留版权声明和相关条款。

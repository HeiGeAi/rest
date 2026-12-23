# 数据与隐私

[回到休息休息](../README.md) · [English](#data-and-privacy)

## 默认行为

“休息休息”使用 macOS 提供的键鼠空闲时长、锁屏和睡眠状态估算休息。调整提醒时机还会参考前台应用标识、全屏状态及音频输入设备是否在运行。设备在运行不一定代表你正在开会。应用不读取麦克风音频，不截屏，不记录按键内容。

咪咪显示并允许互动时，用当前指针位置计算跟视和拖动。手动落点以屏幕序号和相对位置保存。鼠标轨迹、自动散步路线和当次手势不会写入休息记录。

## 可选功能

下列开关在全新安装时均为关闭。升级会保留已有偏好。各项用途不同，关闭任务联动后，若希望停止检查会话文件，请同时关闭趁空提醒。

| 设置 | 数据来源和用途 |
| --- | --- |
| 休息提醒 → Agent 运行时趁空提醒 | 检查本机 Claude Code、Codex 和 Orca 管理的 Antigravity 会话文件时间。对前两种格式会在内存中解析每个候选日志末尾最多 12 KiB，识别结构化的任务状态。片段可能包含正文。 |
| AI 联动 → Orca | 当本机 Orca 正在运行，通过它的命令行工具获取本机任务列表。用任务状态、时间、会话标识等判断进度。 |
| AI 联动 → DSH-pet | 只向本机 `127.0.0.1` 指定端口的 `/dsh-pet-7340/state` 读取状态，默认端口为 `3080`。请使用自己信任的本机服务。 |
| 余额 | 需要开启 Orca 连接。调用本机 Orca 查询账户和用量，Orca 可能向服务方联网刷新。应用在内存中核对账户归属，只保存展示方式和固定的工具偏好。选择关闭后会清空应用中的余额读数。 |

任务和账户响应可能包含标题、回复或身份信息。应用不会把原始响应、账户标识、余额数值、对话或会话路径写入节律文件。其他应用如何保存、刷新和同步各自的数据，取决于那些应用的设置。共享屏幕时可关掉余额显示或使用专注模式。

## 本地记录

在 **设置 → 通用 → 打开本地数据目录** 可以找到 `~/Library/Application Support/local.blake.XiaoXie/`。沿用原有标识是为了兼容早期版本。

- `rhythm_v2.json` 包含提醒偏好、休息统计、目标达成日期、推迟偏好、咪咪互动和小游戏进度。最近 35 个有记录的日期可保留详细数据，累计目标记录单独计算。
- 退出应用后再备份或移动该目录。想重置时先把整个目录移到安全位置，重新启动后会建立新记录。移走前请确认没有正在运行的副本。
- 报告问题时，请勿上传这个目录、账户输出、真实会话文件或未遮挡的余额截图。提供系统版本、应用版本和能重现问题的步骤即可。

## Data and privacy

XiuXiXiuXi estimates breaks using idle time, lock and sleep state. Quiet mode checks the frontmost app, presentation state and whether audio input devices are in use. It does not capture audio, take screenshots or record keystrokes. Mimi follows the current pointer when interactive. Only a manually chosen resting spot is saved as a display index and relative position.

Fresh installs start with integrations off. Upgrades retain saved preferences. The early-break option is independent of task integrations. It checks recent Claude Code, Codex and Orca-managed Antigravity session file timestamps. For the first two, up to 12 KiB from each candidate log’s tail can be parsed in memory for task markers. Such snippets may contain conversation text.

Optional task status comes from a running local Orca instance through its CLI, or a trusted DSH-pet endpoint on `127.0.0.1`, port `3080` by default. Optional balance display also requires Orca. Orca may contact its providers to refresh usage. Turning the display off clears the readings in the app. Other apps have their own data practices.

Use **设置 → 通用 → 打开本地数据目录** to find `rhythm_v2.json`. The file keeps preferences, break history for up to 35 recorded days, goal dates, reminder deferrals and pet and game progress. It does not store account identifiers, balances, raw replies, session paths or transcripts. Quit the app before backing up or moving its data folder. Please keep those files and account screenshots out of public bug reports.

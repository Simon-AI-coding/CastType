# CastType 4K 阅读配置复现指南

**目标**　Mac 上的 ChatGPT 平时为 **100%**。接入映湾扩展屏后，先调到 **220%**，再将主窗口移到电视并铺满可用区域。电视上的中文正文用**苹方中等**。断开后恢复原窗口、缩放和默认字体。

> 给安装 agent 的指令
>
> 按本页安装 CastType，启用登录自启、自动识别映湾和 220% 电视字号，合并浅色与深色阅读配置。保留其他设置。完成连接、断开、重连验收，并分别报告已验证、未验证和需要本人操作的项目。若只换 Mac，保留接收器和电视原设置。

## 1. 先准备 Mac

参考阅读环境为 65 英寸 4K 电视、约 3–4 米观看距离。参考版本为 CastType **1.2（构建 4）**、macOS 27.0.1、统一版 ChatGPT **26.1218.102019**。其他版本先核对是否支持相同的缩放和主题设置。无需复制账号、对话、整份偏好文件或数据库。

1. 在未投屏时，按 [安装说明](README.md#安装) 下载并校验 [v1.2 安装包](https://github.com/Simon-AI-coding/CastType/releases/tag/v1.2)。参考安装位置为 `~/Applications/CastType.app`。已有同一版本时复用现有应用，避免出现两份。
2. 修改前记录原值，将要编辑的配置仅在本机备份。首次配置建议在连接电视前完成。
3. 打开 ChatGPT，在内屏摆好普通窗口，退出全屏和最小化状态。用 **⌘0** 回到 **100%**。若要保留其他日常缩放，就保持该值，断开后会恢复到它。

## 2. 设定 CastType

| 菜单栏 Aa | 推荐值 | 核对方法 |
|---|---|---|
| 目标显示器 | 自动识别映湾 | 只匹配一台名称含「映湾」或「CastBay」的外屏。多台时选择目标，重名先区分名称 |
| 电视字号 | **220%** | 新装默认为 180%，需主动修改 |
| 暂停状态 | 未暂停 | 菜单可点「暂停并恢复原窗口」 |
| 登录时打开 | 开启 | 已勾选就保留。只启动 CastType，ChatGPT 需另行打开 |
| 系统设置 → 隐私与安全性 → 辅助功能 | 允许 CastType | 由这台 Mac 的使用者授权 |

可用菜单设置前三项。安装 agent 也可在 **CastType 尚未启动或已正常退出** 时运行下面的命令。两种方法任选一种。用命令后打开 CastType，再完成登录项和辅助功能设置。

```sh
(
  set -eu
  domain=com.casttype.desktop
  if pgrep -x CastType >/dev/null || defaults read "$domain" visit >/dev/null 2>&1; then
    echo 'Use the Aa menu to restore and quit CastType first.' >&2
    exit 1
  fi
  defaults write "$domain" targetPercent -int 220
  defaults write "$domain" target -string ''
  defaults write "$domain" paused -bool false
)
```

`target` 为空表示自动匹配。窗口尺寸、位置、屏幕标识、投屏前缩放和恢复记录由程序在新 Mac 上采集。不要复制旧机器的 `visit`、`status`、`verifiedPercent` 或登录项文件。

## 3. 复现 ChatGPT 的阅读外观

使用 [Reading-Medium.toml](Profiles/Reading-Medium.toml)。该文件包含两个主题及完整的条件字体规则。以下是参考机的有效值，默认值相同就无需重复写入。

| 项目 | 目标值 | 桌面版设置 |
|---|---|---|
| 外观与高对比度 | 均跟随系统 | `appearanceTheme`、`accessibilityHighContrast` 均为 `"system"` |
| 界面、代码字号 | 14 px、12 px | `sansFontSize = 14`、`codeFontSize = 12` |
| 字体平滑 | 开启 | `useFontSmoothing = true` |
| 浅色 / 深色 | 默认配色，对比度 45 / 60 | 两套主题的 `opaqueWindows = false`，颜色值以配置文件为准 |
| 中文正文 | 条件满足时用 `PingFangSC-Medium` | 两套主题均设 `fonts.content`，保留默认界面字体和代码字体 |

配置文件通常为 `~/.codex/config.toml`。指定了 `CODEX_HOME` 时，先确认应用实际读取的目录。上述普通键位于 `[desktop]` 下。`pagesFontSize` 的 15 px 是 Pages 文字设置，无需改动。聊天窗口的放大由 CastType 控制。

- **首次配置**　若没有 `desktop.appearanceLightChromeTheme` 和 `desktop.appearanceDarkChromeTheme`，将阅读配置的两张主题表合入文件。不要用片段覆盖整份文件。
- **已有主题**　对照两张表逐项合并。要完整复现配色和字重，需两张表都与仓库一致。若需保留已有的自定义主题，只合并各自的 `fonts.content`，说明配色可能不同。已有自定义字体或 `contentFace` 时先核对冲突。避免重复定义表，重复执行时跳过相同项。
- **加载与还原**　保存工作后用 ⌘Q 完全退出 ChatGPT，再打开一次。规则留在文件里，窗口移回不同规格的内屏或缩放离开 220% 时自动使用默认字体。撤销配置时只还原本次改动的键，再重开 ChatGPT。

## 4. 连接与显示

在 **控制中心 → 屏幕镜像** 中选 **映湾投屏 / CastBay**，选「用作扩展显示器」。同一设备可能还提供电视或盒子自带的接收入口。到 **系统设置 → 显示器** 选中映湾，选择 1920 × 1080 高清档，避开标有「低分辨率」的选项。用下表核对结果。

| 项目 | 推荐值 |
|---|---|
| 实际像素 | **3840 × 2160** |
| 界面看起来像 | **1920 × 1080 HiDPI**，横纵方向各用两倍像素绘制 |
| 刷新率 / 镜像 | **60 Hz** / **关闭** |
| 字重触发条件 | 界面 1920 × 1080、像素密度 2 倍、ChatGPT 缩放 220%，三项同时满足 |

普通 1080p 或原生 4K 一倍显示均不会触发该字重。规则按屏幕规格与缩放判断，另一块符合条件的屏幕也会触发。60 Hz 是显示目标，实际无线帧率可能变化。

**沿用原电视和盒子时可跳过以下设置。** 换整套设备时，以下是接收端的参考值，CastType 不会改动它们。

- 映湾开启 4K 接收、开机自启和「投屏时自动打开」。允许后台运行、后台省电豁免和在其他应用上层显示。若搜索不到接收器，先手动打开映湾，确认后台没有被系统清理。
- 小米盒子 HDMI 输出 **3840 × 2160 / 60 Hz**，HDR 设为「跟随片源」，让普通桌面按标准动态范围显示。
- 三星电视可在 [Picture → Expert Settings](https://www.samsung.com/ca/support/tv-audio-video/picture-settings-for-your-samsung-tv/) 试用 **Colour Tone → Warm1**，**Contrast Enhancer、Picture Clarity Settings、LED Clear Motion → Off**。亮度白天 25、夜间 15，对比度 45 仅为试调起点。不同型号的菜单和刻度可能不同，按环境调整。

## 5. 验收与故障定位

| 阶段 | 应看到的结果 |
|---|---|
| 未投屏 | 内屏窗口位置正常，参考缩放 100%，CastType 等待映湾 |
| 首次连接 | 主窗口铺满电视可用区域，Aa 显示「电视模式 · 220% 已核对」。另行确认两套正文规则已加载，中文笔画为中等粗细 |
| 断开 | 窗口回到原屏、原位置和大小，缩放恢复到连接前的值，正文恢复默认 |
| 再连接 | 无需重设字号，重新达到 220%。登录后确认 CastType 自动启动 |

可在每个阶段运行以下只读检查。第一条在英文系统上查看扩展屏的实际像素、界面大小和刷新率。最后一条只查缩放，参考读数依次为 `1`、`2.2`、`1`、`2.2`。默认缩放可能没有记录。不要公开原始显示器信息。

```sh
system_profiler SPDisplaysDataType | grep -E 'Resolution:|UI Looks like:|Mirror:'
defaults read com.casttype.desktop targetPercent
defaults read com.casttype.desktop status
sqlite3 -readonly "${CODEX_HOME:-$HOME/.codex}/.codex-global-state.sqlite" \
  "SELECT DISTINCT value FROM settings WHERE key='electron:window-zoom' LIMIT 2;"
```

- **只移动窗口**　检查 ChatGPT 版本、辅助功能权限和缩放读数。读不到唯一值时，修复后暂停并恢复，再继续投屏。不要直接改数据库。
- **已核对 220% 但字重不变**　该状态只确认缩放。核对屏幕的两种尺寸、两套主题的 `fonts.content` 以及 ChatGPT 是否已重开。
- **没有电视可测**　只报告已配置的项目，保留实际投屏、字重、断开恢复和重连为待验收项。

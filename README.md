# CastType

把 ChatGPT 桌面版放到电视上阅读。接入扩展显示器后，CastType 会先在 Mac 上调好字号，再把窗口移到电视并铺满可用区域。断开或暂停后，恢复投屏前的窗口位置、尺寸和缩放。

**[下载 CastType v1.2（macOS）](https://github.com/Simon-AI-coding/CastType/releases/download/v1.2/CastType.zip)** · [校验文件](https://github.com/Simon-AI-coding/CastType/releases/download/v1.2/SHA256SUMS) · [4K 阅读配置文件](Profiles/Reading-Medium.toml)

**换一台 Mac 或交给 agent 安装**　请按 [4K 阅读配置复现指南](CONFIGURATION.md) 设置登录自启、自动识别映湾、220% 缩放和苹方中等，再验证断开恢复与重连。单独安装应用时默认缩放为 180%。

需要 macOS 13 或更高版本。安装包含 Apple 芯片和 Intel 两种架构。Apple 芯片已实测，Intel 尚未实机验证。应用使用本地签名，未经过 Apple 公证。它是独立工具，与 OpenAI 无隶属关系。

## 安装

下载 ZIP 并解压，把 CastType.app 放入「应用程序」。也可让 agent 执行下面的命令。命令会将应用装入当前用户的应用程序目录，校验下载内容和本地签名，遇到已有安装就停止。不会启动应用、开机自启或改写 ChatGPT 配置。

```sh
(
  set -eu
  dest="$HOME/Applications/CastType.app"
  for app in "$dest" /Applications/CastType.app; do
    if [ -e "$app" ] || [ -L "$app" ]; then
      echo "Already installed or path occupied: $app" >&2
      exit 1
    fi
  done
  temp="$(mktemp -d)"
  clean_casttype_download() {
    if [ -f "$temp/CastType.zip" ]; then unlink "$temp/CastType.zip"; fi
    rmdir "$temp" 2>/dev/null || true
  }
  trap clean_casttype_download EXIT
  cd "$temp"
  curl -q -fLsS --proto '=https' --retry 2 -o CastType.zip 'https://github.com/Simon-AI-coding/CastType/releases/download/v1.2/CastType.zip'
  printf '%s  CastType.zip\n' '99c284955b425d8c8ba6b651dff96bc20336af8e6ee4cfeff497b53eff8fbf7f' | shasum -a 256 -c -
  ditto -x -k CastType.zip .
  codesign --verify --strict --all-architectures CastType.app
  mkdir -p "$HOME/Applications"
  mv -n CastType.app "$dest"
)
```

1. 打开 ChatGPT 主窗口，在电脑上调好平常的尺寸和缩放。再打开 CastType，在「系统设置 → 隐私与安全性 → 辅助功能」允许它控制窗口。若 macOS 阻止打开，请先核对来源与校验值。也可以从源码构建。
2. 在 Mac 控制中心的「屏幕镜像」中选择接收器，设为**扩展显示器**。菜单栏 **Aa → 目标显示器** 默认识别映湾（CastBay），其他显示器可手动选择。镜像模式无法单独移动窗口。
3. **Aa → 电视字号** 默认为 180%，可选 100% 至 250% 或「只移动窗口」。初次调整可能需要几秒，电脑上能看到逐级缩放。需要自动启动时，勾选「登录时打开」。
4. 在电视上确认 Aa 菜单显示目标比例已核对。断开投屏，或点「暂停并恢复原窗口」，检查窗口和字号是否恢复。卸载前先选「恢复并退出 CastType」，再移除应用。

## 4K 阅读配置（可选）

适合想在电视上看大号中文的用户。选 **220%**，实际输出为 3840×2160，界面大小为 1920×1080，每个方向两倍像素。满足这三个条件时，[阅读配置](Profiles/Reading-Medium.toml)让 ChatGPT 正文使用苹方中等。移回不同规格的内屏或改为其他缩放后恢复默认字体。它依据屏幕规格和缩放判断，同规格的另一块屏幕也会触发。

需要这个效果时，请让安装 agent 保留原文件的本地备份，再把配置片段合入当前 ChatGPT 桌面版使用的 `~/.codex/config.toml`。不要上传或覆盖整份个人配置。

- 只有在浅色和深色主题都未配置时，才可合入完整片段。已自定义主题时，分别合并 `desktop.appearanceLightChromeTheme.fonts.content` 和 `desktop.appearanceDarkChromeTheme.fonts.content`，保留其他设置。已有自定义正文字体时，先确认要替换的内容。避免重复定义同一张表。
- 保存后用 ⌘Q 完全退出 ChatGPT 再打开一次。撤销时恢复这两项原值，或移除本次新增且未再编辑的配置段，再重开应用。该规则依赖桌面版的字体和缩放实现，升级后可能需要复测。不会安装字体或改变 macOS 系统字体。

## 隐私与兼容性

- CastType 通过辅助功能操作 ChatGPT 窗口和缩放菜单。菜单无响应时，可以向前台的 ChatGPT 发送缩放快捷键。它只读查询本机设置库中的 `electron:window-zoom`，不读取对话正文，不录屏，不联网。
- 本机偏好设置保存显示器选择、窗口位置、缩放和恢复所需的会话信息。安装包没有预置用户配置、设备名或账号。
- 适配统一版 ChatGPT 桌面端，测试版本为 26.1218.102019。首次启动时若窗口已在电视上，无法精确还原之前的位置。多个窗口共用缩放时，调整可能影响其他窗口。
- 若缩放值有冲突或读取失败，工具会停止调字。将 ChatGPT 切回前台，选择「重新调整并铺满电视」重试。更换本地签名版本后，macOS 可能需要重新授予辅助功能权限。

## 从源码验证和构建

使用安装了 Apple Command Line Tools 的 Mac，在仓库根目录运行以下命令。测试覆盖屏幕重排、原显示器消失、窗口跨屏、连续切换、缩放读数延迟、数据库锁定和冲突值。

```sh
mkdir -p build
swiftc Sources/Rules.swift Sources/Layout.swift Sources/ZoomPlan.swift Tests/main.swift -o build/logic-tests
build/logic-tests
swiftc Sources/ZoomReader.swift Tests/ZoomReader/main.swift -o build/reader-tests
build/reader-tests
./build.sh
```

输出为 `build/CastType.app` 和 `dist/CastType.zip`，不会替换现有安装。

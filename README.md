[简体中文](README.md) | [English](README.en.md)

<p align="center">
  <img src="Assets/MauLeafIcon-1024.png" width="120" alt="MauLeaf">
</p>

<h1 align="center">MauLeaf</h1>

<p align="center">免费开源、轻量原生的 macOS 菜单栏电池充电限制工具</p>
<p align="center">
  <a href="https://github.com/MauriceLiang/MauLeaf/releases/latest"><img alt="Latest stable release" src="https://img.shields.io/github/v/release/MauriceLiang/MauLeaf?label=Stable%20Release"></a>
  <a href="https://github.com/MauriceLiang/MauLeaf/actions/workflows/build-release.yml"><img alt="Build and tests" src="https://github.com/MauriceLiang/MauLeaf/actions/workflows/build-release.yml/badge.svg?branch=main"></a>
  <a href="LICENSE"><img alt="License: Apache 2.0" src="https://img.shields.io/github/license/MauriceLiang/MauLeaf"></a>
</p>

<p align="center">
  <a href="https://github.com/MauriceLiang/MauLeaf/releases/latest">下载正式版</a> ·
  <a href="https://github.com/MauriceLiang/MauLeaf/issues/new?template=bug_report.md">报告问题</a> ·
  <a href="CHANGELOG.md">更新日志</a>
</p>

**MauLeaf** 是一款免费的开源 **MacBook 电池充电管理 / macOS battery charge limiter**，基于 SwiftUI + AppKit 与自研 AppleSMC 控制器。它专注于 **充电上限**和**本次充满**：常驻菜单栏、绿色叶子图标、无需独立主窗口，不依赖 batt。

> [!NOTE]
> **MauLeaf v1.3.5**：应用 1.3.5 / Helper 1.8.2 / XPC v10。修复 MagSafe 3 绿灯恢复，缩短重新接电后的限充恢复等待，改善供电图状态切换及面板重新打开时的数据连续性。保留深色界面、固件安全恢复及轻量化设计。[正式版更新说明](docs/releases/v1.3.5.md)。

> [!CAUTION]
> **正式版不等于通用硬件兼容。** 当前新建充电限制只允许 **MacBookPro18,1（M1 Pro）+ macOS 15 + mBoot-20457.41.3 + arm64**。macOS 26/27、Intel 和其他未经验证的设备不能开启新的固件限充。其他环境可以尝试查看电量，但不应期待限充可用。实际停止/恢复充电的百分比仍需要完整真机验证；寄存器读回成功不代表充电行为已经完全验证。


## 应用预览

### 中文界面

| 供电状态（简洁模式） | 供电详情（展开模式） |
| --- | --- |
| <a href="docs/screenshots/zh-power-compact.webp"><img src="docs/screenshots/zh-power-compact.webp" width="300" alt="MauLeaf 中文界面：电池供电状态、限制充电、本次充满与设置"></a> | <a href="docs/screenshots/zh-power-flow.webp"><img src="docs/screenshots/zh-power-flow.webp" width="300" alt="MauLeaf 中文界面：电池向系统供电的实时功率流向图"></a> |

### English UI

| Power Flow | Compact Power Status |
| --- | --- |
| <a href="docs/screenshots/en-power-flow.webp"><img src="docs/screenshots/en-power-flow.webp" width="300" alt="MauLeaf English interface: battery-to-system power-flow diagram"></a> | <a href="docs/screenshots/en-power-compact.webp"><img src="docs/screenshots/en-power-compact.webp" width="300" alt="MauLeaf English interface: compact On Battery status and charging controls"></a> |

<sub>macOS 深色模式真实截图。供电详情支持显示或隐藏；隐藏图表时仍保留电源状态。</sub>

## 快速入口

| 我想要… | 入口 |
| --- | --- |
| 下载正式版安装包 | [GitHub 最新正式 Release](https://github.com/MauriceLiang/MauLeaf/releases/latest) |
| 先确认我的 Mac 是否能用 | [兼容性与安全限制](docs/COMPATIBILITY.md) |
| 了解功能和具体操作 | [下方功能与操作](#功能与操作) |
| 下载后打不开或限制无法启用 | [只读诊断与故障 Issue](#无法使用运行诊断脚本并提交-issue) |

### Helper 版本管理与卸载

MauLeaf 的应用版本与特权 Helper 版本独立。每次启动只读检查 XPC 协议是否兼容：兼容时沿用已安装的 Helper，升级界面不会重复要求管理员密码；仅在**已安装旧 Helper 不兼容**时，才申请一次管理员授权升级。首次安装仍由用户主动开启限充触发。升级会保留原始固件快照和恢复任务，失败时尝试恢复旧版可用组件。版本不匹配时，应用使用内置 Helper 的精确版本安全替换，保留恢复记录。

**设置 → 退出时移除组件**默认关闭：正常退出将恢复任务交给 Helper，应用无需等待固件恢复；开启后后台会在恢复验证通过时移除 Helper、LaunchDaemon 和脚本，关闭则保留组件。卸载前建议开启并正常退出，确认完成后再删除 App。若后台任务未被可靠接收，正常退出仍会报告失败；恢复条件不足时保留恢复组件。

## 下载与安装

从 [最新正式版 Release](https://github.com/MauriceLiang/MauLeaf/releases/latest) 下载 **macOS Apple Silicon arm64 DMG**，打开后将 MauLeaf.app 拖入「应用程序」，再启动应用。

本项目当前使用 **ad-hoc 代码签名，尚未进行 Apple Developer ID 签名与公证**。如果 macOS 提示无法验证开发者，请先确认下载来源为本仓库官方 Release，再到「系统设置 → 隐私与安全性」查看系统是否提供允许打开的选项；不建议关闭系统安全保护或使用不明安装脚本。

**启动不需要管理员密码，也不会自动安装 Helper 或开启限制充电。** 可以直接查看电量、供电状态并预先选择充电上限。首次主动点击「限制充电」右侧的「未启用」后，应用才按需请求安装/更新特权 Helper 所需的管理员授权，并在用户确认后执行受保护的固件写入。

## 功能与操作

| 功能 | 当前行为 |
| --- | --- |
| 供电状态和实时功率 | 菜单栏绿色叶子；显示电池、适配器和系统的功率流向，面板打开时约每 2 秒采样；关闭详情图仅保留供电状态 |
| 限制充电 | 点击顶部状态卡的「未启用」开启；再次点击已启用状态关闭 |
| 充电上限 | 50–95% 滑杆，70 / 75 / 80 / 85 / 90 / 95% 预设；未启用时仅保存设置 |
| 本次充满 | 点击顶部状态卡开始或取消；仅在 MauLeaf 已启用限充时可开始 |
| 动态保电 | 可选；超出目标电量时尝试保持当前电量，关闭后在已测试机型可能出现拔电识别延迟 |
| 设置 | 显示供电详情、中文/English、动态保电、退出时移除组件及充电控制重置 |
| 退出 | 自动使用已保存的组件移除开关；后台接收恢复任务后快速退出 |

首次启用限充前，Helper 会将 bfF0、bfD0、bfE0 的原始值和设备身份保存到 root 拥有的恢复快照。修改充电上限或执行「本次充满」不会覆盖这份原始快照。关闭限充时会恢复三个原始值并读回验证；状态不明或恢复失败时不会假装成功。

### 与 macOS「优化电池充电」一起使用

如果你在 MauLeaf 中设置了固定的充电上限（例如 **85%**），**建议手动关闭 macOS 自带的「优化电池充电」**，让充电上限由 MauLeaf 单独管理。macOS 会根据使用习惯决定是否在约 80% 暂缓继续充电；两者同时开启时，即使 MauLeaf 设置为 85%，电池也可能先停在 80%，「本次充满」也可能受到系统延迟充电影响。**这不一定代表 MauLeaf 发生故障，也不意味着两者必然冲突。**

- **启用 MauLeaf 固定限充时：** 可以在「系统设置 → 电池 → 电池健康（或电池健康信息）→ 优化电池充电」中手动关闭。不同 macOS 版本的设置入口可能略有不同。
- **没有使用 MauLeaf 限充时：** 建议保留或重新开启 macOS「优化电池充电」，由系统根据使用习惯管理充电。
- **不是强制条件：** MauLeaf 不会自动修改该系统开关，也不要求关闭电池健康管理、温度保护或其他系统安全机制。

> [!NOTE]
> MauLeaf 的实际充电停止和恢复阈值仍需要进一步真机验证。关闭 macOS「优化电池充电」只是减少策略叠加的干扰，**不能保证 MauLeaf 必然在设定百分比停止充电**。

### 退出与卸载

| 「退出时移除组件」设置 | 每次正常退出的行为 | 管理员密码 |
| --- | --- | --- |
| 关闭（默认） | 后台恢复并验证原始固件，保留 Helper 与 launchd 注册 | 正常情况下不需要 |
| 开启 | 后台验证恢复后删除 Helper、LaunchDaemon 和脚本；确认完成后再删除 App | 已安装匹配 Helper 时不需要 |

未插电时，只有满足已验证的设备身份、双重电源检测、电量至少 30%、原始快照等全部条件，才允许精确恢复。**只有后台任务可靠保存后才允许快速退出；恢复失败时保留数据并阻止清理。** 强制退出、应用崩溃或直接将 App 扔进废纸篓，都不保证执行固件恢复。

**推荐卸载方式：**先在设置中开启「退出时移除组件」，正常退出并确认清理成功，再将 MauLeaf.app 移入废纸篓。如果此前选择保留组件且需要手动补救，可在 App 尚未被删除时运行仓库提供的卸载脚本：

~~~bash
sudo "/Applications/MauLeaf.app/Contents/Resources/MauLeafNativeControl/uninstall-native-firmware-helper.sh"
~~~

这条命令用于**卸载**，与下文完全不需要 sudo 的**诊断脚本**不同。不要在尚未恢复固件时手动删除 Helper 或 root-owned 快照。

## 无法使用？运行诊断脚本并提交 Issue

如果遇到打开后没有菜单栏图标、无法启用充电限制、状态显示「未知」、Helper 安装失败、授权反复弹出、退出恢复失败等问题，请不要直接修改 SMC 寄存器或删除系统恢复文件。

**第一步：在终端下载并运行仓库自带的只读诊断脚本。**

~~~bash
curl -fL https://raw.githubusercontent.com/MauriceLiang/MauLeaf/main/Scripts/diagnose-mauleaf.sh -o MauLeaf-diagnose.sh
bash ./MauLeaf-diagnose.sh
~~~

也可克隆仓库后执行：

~~~bash
bash Scripts/diagnose-mauleaf.sh
~~~

脚本只显示 macOS 版本、机型、系统固件版本、架构、电源/电量、标准安装位置的 App 版本与签名结果、Helper/LaunchDaemon/恢复目录是否可见，以及 launchd 注册状态。**不需要 sudo，不进行固件读写、不修改任何系统服务、不联网提交结果；不采集序列号、用户名、IP、密码、完整系统日志或快照内容。** root 保护文件可能无法被普通用户查看，因此「不可见」不代表文件不存在。

**第二步：[创建故障 Issue](https://github.com/MauriceLiang/MauLeaf/issues/new?template=bug_report.md)。** 请提供：

1. 具体遇到的问题、复现步骤，以及预期和实际结果。
2. 使用的 MauLeaf 版本、操作时是否连接电源；如有错误提示，可附脱敏截图。
3. 将终端打印的完整诊断报告复制到 Issue 模板的「诊断输出」栏。

提交前请再次检查输出与截图，不要公开管理员密码、设备序列号、个人路径、令牌或包含隐私的系统日志。诊断脚本不是修复脚本；结果用于确认兼容性、授权及服务状态，方便维护者定位问题。

[查看诊断脚本源码](Scripts/diagnose-mauleaf.sh) · [查看已有 Issues](https://github.com/MauriceLiang/MauLeaf/issues)

## 开发与限制

~~~bash
git clone https://github.com/MauriceLiang/MauLeaf.git
cd MauLeaf
bash tests/run.sh
~~~

自动化测试使用模拟 SMC，不会写入真实硬件。发布仅构建 arm64 DMG，CI 负责校验文件；新版本开发遵循明确启用、最小权限、原始快照和失败保留的保护原则。

- 已验证系统与机型：[兼容性及安全限制](docs/COMPATIBILITY.md)
- 固件实现与安全边界：[Native firmware backend](docs/NATIVE_FIRMWARE_BACKEND.md)
- 充电行为与已知限制：[Charging behavior](docs/CHARGING.md)
- 历史变更：[CHANGELOG.md](CHANGELOG.md)

## 许可证

[Apache License 2.0](LICENSE)，保留原 ChargeCap 的 [MIT 声明](LICENSES/ChargeCap-Original-MIT.txt)。

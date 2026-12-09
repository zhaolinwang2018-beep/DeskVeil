# DeskVeil（静幕）

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-black.svg)](https://github.com/zhaolinwang2018-beep/DeskVeil/releases)
[![Swift](https://img.shields.io/badge/Swift-Native%20SwiftUI%20%2B%20AppKit-F05138.svg)](#)
[![爱发电](https://img.shields.io/badge/%E7%88%B1%E5%8F%91%E7%94%B5-Sponsor-946ce6.svg)](https://ifdian.net/a/deskveil)

> **macOS 离席隐私锁屏护罩 & AI 编程工具实时进度 / 桌面审批伴侣**  
> **Native macOS lock-screen veil, per-app privacy shield & live AI coding agent approval center (100% local, zero ports).**

**DeskVeil（静幕）** 是一款 100% 纯原生 Swift（SwiftUI + AppKit）编写的 macOS 轻量级工具。离开工位时一键锁定键鼠操作，让编译、训练与 AI 编程 Agent 在后台持续运行；未锁屏时则在桌面右上角提供零打扰的审批直批与任务完成提醒。

---

## 核心特性

- **多屏全屏锁屏护罩**
  - 锁定期间自动覆盖全部显示器，隐藏 Dock 与菜单栏并拦截 `⌘Q` / `⌘Tab` / `⌘W` / `⌘H` 等快捷键，防止误触或退出护罩。
  - 6 款锁屏外观主题：**磨砂玻璃（15%~100% 模糊强度）**、**透明监看（0%~100% 透明度）**、**极光靛蓝**、**曜石深空**、**琥珀暮光**、**青瓷微澜**。
  - Apple 极简风格低功耗动态流体光效、锁屏弹性过渡与输错密码抖动反馈，支持「简洁锁屏模式」与「全屏外观预览」。
- **应用隐私遮罩（黑名单 / 白名单）**
  - **黑名单模式**：默认自动隐藏黑名单软件（如微信、WPS、飞书、钉钉等），解锁后自动恢复；也可选「按窗口 Z-order 智能局部遮黑」，绝不遮挡盖在前面的正常窗口。
  - **白名单模式**：全屏涂黑，仅精准镂空透出白名单中指定的软件窗口（如终端、IDE）。
  - 基于 CoreGraphics 窗口边界与 Bundle ID，**无需申请屏幕录制或辅助功能权限**。
- **Touch ID 直触解锁 + 独立应用密码**
  - 集成 macOS 原生 `LocalAuthenticationEmbeddedUI`（`LAAuthenticationView`），锁屏界面直接轻触 Touch ID 即可解锁，无需点击弹窗。
  - 本地独立密码采用 `CryptoKit` 加盐迭代 HMAC-SHA256 哈希存储，支持连续输错冷却与 macOS 系统验证重置密码。
- **防休眠 / 保持常亮**
  - 基于 `IOKit` 电源断言，分别控制锁屏期间「保持后台运行」与「保持屏幕常亮」，解锁后自动释放。
- **AI 编程工具实时进度 & 桌面悬浮弹窗（纯本地、零端口）**
  - 内置零依赖原生 CLI / stdio MCP 助手 `deskveil-status`，自动检测并安全接入（修改前自动生成 `.deskveil.bak` 备份）：
    - **Claude Code / Codex**：原生 Hooks + `PermissionRequest` 同步直批，未锁屏时右上角弹出毛玻璃卡片，**无需切窗口直接点「同意 / 拒绝」**。
    - **Antigravity**：原生 `hooks.json`（`PreInvocation` + `Stop`）+ 本地 stdio MCP，自动同步运行状态与任务完成弹窗。
    - **Cursor / Gemini CLI / OpenCode / Kimi Code / 其他 MCP 工具**：自动配置或一键复制 `mcp.json` 片段，暴露 `update_lock_status` 与 `clear_lock_status` 工具。
  - **任务完成悬浮提醒**：AI 任务完成或失败时右上角弹出绿色/红色轻提醒，点击 **「进入查看结果」** 一键切回对应软件窗口（12 秒后自动收起）。
  - **锁屏安全隔离**：锁屏状态下自动隐藏交互审批窗，杜绝未解锁误点同意。

---

## 下载与安装

### 方式一：直接下载 DMG（推荐）
1. 前往本仓库右侧的 **[Releases](https://github.com/zhaolinwang2018-beep/DeskVeil/releases)** 页面下载最新版的 `DeskVeil.dmg`。
2. 双击 `DeskVeil.dmg`，将 `DeskVeil.app` 拖入 **`Applications`（应用程序）** 文件夹。
3. **首次打开说明**（未经过 Apple Developer 公证的本地签名版本）：
   - 若 macOS 提示「无法验证开发者」或「应用已损坏」，在终端执行以下命令移除下载隔离标记后即可正常打开：
     ```bash
     xattr -cr /Applications/DeskVeil.app
     ```
   - 系统要求：**macOS 13.0 (Ventura) 及以上**（Apple Silicon `arm64`）。

### 方式二：从源码本地编译打包
需要已安装 Xcode Command Line Tools（Swift 5.9+）：

```bash
git clone git@github.com:zhaolinwang2018-beep/DeskVeil.git
cd DeskVeil
./scripts/build_dmg.sh
```

编译完成后产物位于：
- 应用包：`dist/DeskVeil.app`
- 安装镜像：`dist/DeskVeil.dmg`

---

## 命令行与 MCP 用法

`DeskVeil.app` 内置的辅助程序位于 `/Applications/DeskVeil.app/Contents/MacOS/deskveil-status`：

```bash
# 上报任务状态
deskveil-status running "正在构建项目" --tool "Codex" --id "build"
deskveil-status waiting "等待确认"     --tool "Codex" --id "build"
deskveil-status done    "构建完成"     --tool "Codex" --id "build"
deskveil-status fail    "构建失败"     --tool "Codex" --id "build"
deskveil-status clear                  --id "build"

# 作为本地 stdio MCP Server 启动
deskveil-status mcp
```

状态与审批数据 100% 仅保存在本机 `~/Library/Application Support/local.deskveil.app/`，不联网、不上传任何代码或提示词。

---

## 项目结构

```text
DeskVeil/
├── Package.swift                               # Swift Package 清单（DeskVeil + deskveil-status）
├── Resources/
│   ├── icon_source.jpg                         # 应用图标源文件
│   └── integrate.md                            # 随包附带的 AI 工具接入说明
├── Sources/
│   ├── DeskVeilShared/                         # 共享状态模型、本地存储与审批协议
│   ├── DeskVeilStatus/                         # 零依赖 CLI & stdio MCP 助手
│   └── DeskVeil/
│       ├── AppDelegate.swift                   # 菜单栏常驻、Dock 策略与锁屏退出拦截
│       ├── Core/                               # 锁屏、密码、Touch ID、防休眠、快捷键、隐私遮罩、审批弹窗、Hooks 集成
│       └── UI/                                 # SwiftUI 控制台与锁屏界面
└── scripts/
    └── build_dmg.sh                            # 一键编译、生成 AppIcon.icns、签名并打包 DMG
```

---

## 注意事项

- 静幕是一款桌面级轻量锁屏护罩，适合短时离席时锁定键鼠并保持后台任务运行；如需系统级账户安全保护，请使用 macOS 系统自带锁屏（`⌃⌘Q`）。

---

## English Overview

**DeskVeil** is a 100% native macOS utility written in Swift (SwiftUI + AppKit) designed for developers running AI coding agents (Claude Code, Codex, Antigravity, Cursor, Gemini CLI, OpenCode, Kimi Code, etc.):

- **Multi-Monitor Lock Screen Veil**: Lock keyboard & mouse input while keeping builds and AI tasks running (`IOKit` power assertions), with 6 themes (Frosted Glass, Transparent Monitor, and 4 Apple-style animated ambient themes).
- **Per-App Privacy Shield (Blacklist / Whitelist)**: Automatically hide sensitive apps like WeChat/WPS on lock (restored on unlock), or apply Z-order-aware window black-out masking — zero Screen Recording or Accessibility permissions required.
- **Direct Touch ID & Local Password**: Native `LocalAuthenticationEmbeddedUI` Touch ID unlock directly on the lock screen, plus salted `CryptoKit` local password fallback.
- **Floating Approval & Completion Popups**: Native `PermissionRequest` hook integration for Claude Code & Codex (approve/deny directly from a floating top-right glass card without switching windows), plus one-click jump-to-window completion alerts for Antigravity and MCP tools.

---

## 赞助与支持（Sponsor）

如果 **DeskVeil（静幕）** 帮到了你的日常 AI 编程与办公，欢迎给仓库点一颗 ⭐ Star，或者在爱发电请作者喝杯咖啡支持持续迭代：

- **爱发电主页**：[https://ifdian.net/a/deskveil](https://ifdian.net/a/deskveil)

---

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see the [LICENSE](LICENSE) file for details.

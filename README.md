<div align="center">

<img src="Resources/icon_source.jpg" width="112" height="112" alt="DeskVeil Icon" style="border-radius: 24px;" />

# DeskVeil（静幕）

**离席不中断 AI 干活，办公不泄露桌面隐私 · 100% 原生 Swift 打造的 macOS 锁屏与 AI 编程伴侣**

*Native macOS lock-screen veil, per-app privacy shield, and real-time AI coding agent approval & completion center — 100% local, zero ports.*

[![Release](https://img.shields.io/github/v/release/zhaolinwang2018-beep/DeskVeil?color=0ea5e9&label=Download%20DMG)](https://github.com/zhaolinwang2018-beep/DeskVeil/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-black.svg)](https://github.com/zhaolinwang2018-beep/DeskVeil/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138.svg)](#)
[![爱发电 Sponsor](https://img.shields.io/badge/%E7%88%B1%E5%8F%91%E7%94%B5-%E8%B5%9E%E5%8A%A9%E6%94%AF%E6%8C%81-946ce6.svg)](https://ifdian.net/a/deskveil)

[直接下载最新版 DMG](https://github.com/zhaolinwang2018-beep/DeskVeil/releases/latest) · [演示预览](#演示效果) · [核心特性](#核心特性) · [AI 工具接入](#支持的-ai-编程工具) · [从源码编译](#从源码本地编译) · [赞助与支持](#赞助与支持sponsor)

</div>

---

## 演示效果

<div align="center">

| 演示 1：锁屏与隐私保护 | 演示 2：实时交互与悬浮提醒 |
| :---: | :---: |
| <img src="Resources/demo_1.gif" alt="DeskVeil Demo 1" width="420" /> | <img src="Resources/demo_2.gif" alt="DeskVeil Demo 2" width="420" /> |

</div>

---

## 为什么做 DeskVeil（静幕）？

用 **Claude Code、Codex、Antigravity、Cursor** 等 AI 编程工具时，日常有两个高频痛点：
1. **短暂离席不想合盖**：希望后台构建与 AI Agent 继续跑，但又怕旁人看到微信/飞书/WPS 里的敏感内容或误触键鼠；
2. **后台跑任务反复切窗口**：刷网页或看文档时，不知道 AI 什么时候停下来等你审批、向你提问，或者已经跑完了。

**DeskVeil（静幕）** 用纯原生 Swift（SwiftUI + AppKit，无 Electron、无 WebView、零联网）一次解决这两个问题。

---

## 核心特性

### 1. 多屏极简锁屏护罩 + Apple 风格动态光效
- **多显示器同步锁定**：隐藏 Dock 与菜单栏，锁屏期间拦截 `⌘Q` / `⌘Tab` / `⌘W` / `⌘H` 等快捷键，解锁后自动恢复。
- **6 款锁屏外观**：**磨砂玻璃**（15%~100% 模糊强度）、**透明监看**（0%~100% 桌面透明度）、**极光靛蓝**、**曜石深空**、**琥珀暮光**、**青瓷微澜**。
- **丝滑微动效**：低功耗 30fps 流体环境光效、弹性进入过渡、呼吸状态灯、输错密码水平抖动，支持「简洁锁屏模式」与「全屏预览」。

### 2. 应用隐私遮罩（黑名单 / 白名单）
- **黑名单模式（默认自动隐藏）**：离席锁屏时自动隐藏微信、WPS、飞书、钉钉等黑名单软件，解锁后自动恢复；也支持切换为 **按窗口前后层级（Z-order）智能局部遮黑**，绝不遮盖盖在前面的正常窗口。
- **白名单模式**：全屏涂黑，仅精准镂空透出白名单里指定的软件（如终端、IDE）。
- **零高危权限**：基于 CoreGraphics 窗口边界与 Bundle ID，**无需屏幕录制权限，也无需辅助功能权限**。

### 3. Touch ID 直触解锁 + 本地独立密码 + 防休眠
- **原生嵌入式 Touch ID**：基于 `LocalAuthenticationEmbeddedUI`（`LAAuthenticationView`），锁屏界面直接轻触指纹即解锁，无需额外弹窗。
- **本地加盐哈希密码**：基于 `CryptoKit` 迭代 HMAC-SHA256 存储，支持输错冷却与 macOS 系统验证重置。
- **IOKit 电源断言**：独立控制锁屏期间「保持后台运行」与「保持屏幕常亮」，解锁自动释放。

### 4. AI 编程实时进度 + 桌面悬浮审批 / 提问 / 完成弹窗
- **纯本地、零端口、零上传**：内置 500KB 零依赖原生助手 `deskveil-status`（CLI + stdio MCP），所有状态仅存在 `~/Library/Application Support/local.deskveil.app/`。
- **三类智能悬浮卡片**（仅在未锁屏时弹出，锁屏期间严格隔离防误点）：
  - 🟠 **权限审批弹窗**：Claude Code / Codex CLI 支持直接点击 **「同意 / 拒绝」** 同步回传决策；Codex Desktop 及其他工具支持一键 **「前往审批」** 切回对应软件前台。
  - 🔵 **AI 提问提醒**：检测到 `request_user_input` / `ask_question` / `AskUserQuestion` 提问时弹出 **「XX 向你提问 · 前往回复」**。
  - 🟢 **任务完成提醒**：任务完成或失败时右上角弹出轻提醒（12 秒自动收起），点击 **「进入查看结果」** 一键跳转窗口。

---

## 支持的 AI 编程工具

| 工具 | 接入方式 | 支持能力 |
| :--- | :--- | :--- |
| **Claude Code** | 原生 Hooks（一键自动备份写入） | 锁屏进度 · 同步直批（同意/拒绝）· 提问提醒 · 完成弹窗 |
| **Codex Desktop & CLI** | 原生 Hooks + 只读 SQLite 实时监听 | 锁屏进度 · 权限审批弹窗 · 提问提醒 · 完成弹窗 |
| **Antigravity** | 原生 `hooks.json` + 本地 stdio MCP | 锁屏进度 · 提问提醒 · 完成弹窗 · 一键跳转 |
| **Cursor** | 原生 `~/.cursor/hooks.json` + 本地 stdio MCP | 锁屏进度 · 全自动运行与完成弹窗 · 一键跳转 |
| **Gemini CLI** | 本地 stdio MCP + 自动写入全局 `GEMINI.md` 规则 | 锁屏进度 · 审批与完成提醒 · 一键跳转 |
| **Windsurf / Trae / Kiro / CodeBuddy / OpenCode / Kimi Code** | 一键自动接入本地 stdio MCP | 锁屏进度 · 审批与完成提醒 · 一键跳转 |
| **其他自定义工具** | 复制 `mcp.json` 或 CLI 命令 | 暴露 `update_lock_status` / `clear_lock_status` |

---

## 安装使用

### 直接下载 DMG（推荐）
1. 前往 **[Releases](https://github.com/zhaolinwang2018-beep/DeskVeil/releases/latest)** 下载最新版的 `DeskVeil.dmg`。
2. 双击打开，将 `DeskVeil.app` 拖入 **`Applications`（应用程序）** 文件夹。
3. **首次打开说明**（当前为免费开源本地签名版本，尚未经过 Apple Developer 公证）：
   - 如果 macOS 提示「无法验证开发者」或「应用已损坏」，在终端运行一次下方命令移除下载隔离标记即可正常打开：
     ```bash
     xattr -cr /Applications/DeskVeil.app
     ```
   - 系统要求：**macOS 13.0 (Ventura) 及以上**（Apple Silicon `arm64`）。

### 从源码本地编译
需安装 Xcode Command Line Tools（Swift 5.9+）：

```bash
git clone https://github.com/zhaolinwang2018-beep/DeskVeil.git
cd DeskVeil
./scripts/build_dmg.sh
```

编译产物位于 `dist/DeskVeil.app` 和 `dist/DeskVeil.dmg`。

---

## English Overview

**DeskVeil** is an open-source, 100% native macOS utility written in Swift (SwiftUI + AppKit) for developers running AI coding agents (**Claude Code, Codex, Antigravity, Cursor, Gemini CLI, OpenCode, Kimi Code**):

- **Multi-Monitor Lock Screen Veil**: Lock keyboard & mouse input while keeping builds and AI agents running (`IOKit` power assertions), with 6 themes (Frosted Glass, Transparent Monitor, and 4 Apple-style animated ambient themes).
- **Per-App Privacy Shield**: Auto-hide blacklisted apps (WeChat, WPS, Slack, etc.) on lock and restore on unlock, or apply Z-order-aware window masking / whitelist-only mode — zero Screen Recording or Accessibility permissions required.
- **Direct Touch ID & Local Password**: Native `LocalAuthenticationEmbeddedUI` Touch ID unlock directly on the lock screen plus salted `CryptoKit` local password fallback.
- **Floating Approval, Question & Completion Popups**: Native `PermissionRequest` / `PreToolUse` / `Stop` hooks + read-only Codex Desktop event watcher + local stdio MCP server (`update_lock_status`, `clear_lock_status`), 100% offline with zero open ports.

---

## 赞助与支持（Sponsor）

**DeskVeil（静幕）** 完全免费开源。如果它提升了你的日常开发效率，欢迎给仓库点一颗 ⭐ **Star**，或在爱发电请作者喝杯咖啡支持持续迭代（后续将用于申请 Apple Developer 公证签名，让大家实现零命令双击即用）：

- 💜 **爱发电主页**：[https://ifdian.net/a/deskveil](https://ifdian.net/a/deskveil)

---

## License

Released under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for details.

import SwiftUI
import AppKit

struct ShortcutRecorderView: View {
    @Binding var binding: ShortcutBinding
    var onUpdate: (ShortcutBinding) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var hintError: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                Button(isRecording ? "按组合键 · Esc 取消" : binding.displayString) {
                    if isRecording {
                        stopRecording()
                    } else {
                        startRecording()
                    }
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .cyan : nil)
            }
            if let hintError {
                Text(hintError)
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        hintError = nil
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape
                stopRecording()
                return nil
            }
            let carbonMods = ShortcutBinding.carbonModifiers(from: event.modifierFlags)
            guard ShortcutBinding.hasRequiredPrimaryModifier(carbonMods) else {
                hintError = "请至少按住 ⌘、⌃ 或 ⌥ 中的一个修饰键"
                return nil
            }
            let newBinding = ShortcutBinding(keyCode: UInt32(event.keyCode), carbonModifiers: carbonMods)
            binding = newBinding
            onUpdate(newBinding)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

struct GeneralSettingsPageView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("通用设置")
                        .font(.system(size: 20, weight: .bold))
                    Text("管理全局锁屏快捷键、登录自启、Dock 显示及应用信息。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                // Global Shortcut
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("启用全局锁屏快捷键", isOn: $model.shortcutEnabled)
                        .font(.system(size: 13, weight: .semibold))

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("锁屏组合键")
                                .font(.system(size: 13))
                            Text("在任意应用中按下此组合键即可立即锁屏。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        ShortcutRecorderView(binding: $model.shortcutBinding) { newBinding in
                            model.updateShortcut(newBinding)
                        }
                        Button("恢复默认") {
                            model.resetShortcutToDefault()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .disabled(!model.shortcutEnabled)

                    if let err = model.shortcutError {
                        Text(err)
                            .font(.system(size: 11))
                            .foregroundColor(.red)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Startup & Dock
                VStack(alignment: .leading, spacing: 12) {
                    Text("启动与 Dock")
                        .font(.system(size: 14, weight: .semibold))

                    Toggle(isOn: Binding(
                        get: { model.loginItemStatus == .enabled },
                        set: { model.toggleLoginItem($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("登录时自动启动")
                                .font(.system(size: 13, weight: .medium))
                            Text(loginItemSubtitle)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    if model.loginItemStatus == .requiresApproval {
                        Button("打开系统登录项设置") {
                            model.loginItemManager.openSystemLoginItemsSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Divider()

                    Toggle(isOn: $model.alwaysShowDockIcon) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("始终在 Dock 中显示图标")
                                .font(.system(size: 13, weight: .medium))
                            Text("关闭后，关闭控制台窗口时仅保留顶部菜单栏图标。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // About Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("关于静幕（DeskVeil）")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("版本 1.0.0 · 本地开源净室版")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Text("纯本地运行，不联网、无商业授权限制。离席时在当前桌面铺设轻量护罩，锁住键鼠并实时展示 AI 编程进度。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(24)
        }
    }

    private var loginItemSubtitle: String {
        switch model.loginItemStatus {
        case .enabled:
            return "已开启，登录 Mac 时将自动启动静幕。"
        case .requiresApproval:
            return "需要在 macOS「系统设置 → 登录项」中允许静幕后台运行。"
        case .disabled:
            return "登录这台 Mac 时自动打开静幕。"
        case .unavailable(let msg):
            return msg
        }
    }
}

struct MainConsoleView: View {
    @ObservedObject var model: AppModel
    @State private var firstLockPwd = ""
    @State private var firstLockConfirm = ""
    @State private var firstLockError: String?

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(SidebarSection.allCases, selection: $model.selectedSection) { section in
                    Label(section.title, systemImage: section.icon)
                        .tag(section)
                        .padding(.vertical, 3)
                }
                .listStyle(.sidebar)

                Divider()

                Button {
                    model.showHelpSheet = true
                } label: {
                    HStack {
                        Image(systemName: "questionmark.circle")
                        Text("使用说明")
                        Spacer()
                    }
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 220)
        } detail: {
            VStack(spacing: 0) {
                if let notice = model.bannerNotice {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundColor(.cyan)
                        Text(notice)
                            .font(.system(size: 12))
                        Spacer()
                        Button {
                            model.bannerNotice = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.cyan.opacity(0.12))
                }

                Group {
                    switch model.selectedSection {
                    case .dashboard:
                        DashboardPageView(model: model)
                    case .appearance:
                        AppearancePageView(model: model)
                    case .privacyShield:
                        PrivacyShieldPageView(model: model)
                    case .liveStatus:
                        LiveStatusPageView(model: model)
                    case .password:
                        PasswordPageView(model: model)
                    case .general:
                        GeneralSettingsPageView(model: model)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 780, minHeight: 540)
        .sheet(isPresented: $model.showFirstLockPasswordSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("首次锁屏前请设置应用密码")
                    .font(.system(size: 16, weight: .bold))
                Text("这是你离开后用来解锁桌面的独立密码（至少 6 个字符）。设置完成后可立即锁屏。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                NativeSecureField(placeholder: "设置新密码（至少 6 位）", text: $firstLockPwd, autoFocus: true, onSubmit: submitFirstPassword)
                    .frame(height: 26)
                NativeSecureField(placeholder: "再次确认密码", text: $firstLockConfirm, onSubmit: submitFirstPassword)
                    .frame(height: 26)
                if let firstLockError {
                    Text(firstLockError)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                }
                HStack {
                    Spacer()
                    Button("取消") {
                        model.showFirstLockPasswordSheet = false
                    }
                    Button("设置并立即锁屏") {
                        submitFirstPassword()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }
            }
            .padding(20)
            .frame(width: 380)
        }
        .sheet(isPresented: $model.showHelpSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("静幕（DeskVeil）使用说明")
                    .font(.system(size: 16, weight: .bold))
                VStack(alignment: .leading, spacing: 8) {
                    Text("• 离开与返回：点击「立即锁屏」、按下全局快捷键（默认 ⌘⌥L）或点击顶部菜单栏图标即可锁定所有屏幕；返回时输入应用密码或使用 Touch ID 解锁。")
                    Text("• 保护范围：静幕在当前桌面上铺设轻量锁屏护罩并锁定键鼠操作，适合短暂离席时保持工作与 AI 任务持续运行；如需系统级登录安全，请使用 macOS 系统锁屏。")
                    Text("• 后台保活：开启「保持唤醒」后，锁定期间会通过 IOKit 阻止系统休眠，解锁后自动释放。")
                    Text("• AI 实时进度：通过本地 Hooks 或 stdio MCP 将脱敏状态写入本机目录，零端口、纯离线。")
                }
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                HStack {
                    Spacer()
                    Button("关闭") { model.showHelpSheet = false }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .frame(width: 440)
        }
    }

    private func submitFirstPassword() {
        firstLockError = nil
        guard firstLockPwd.count >= 6 else {
            firstLockError = "请使用至少 6 个字符设置密码。"
            return
        }
        guard firstLockPwd == firstLockConfirm else {
            firstLockError = "两次输入的密码不一致。"
            return
        }
        do {
            try model.setInitialPassword(firstLockPwd, andLock: true)
            firstLockPwd = ""
            firstLockConfirm = ""
        } catch {
            firstLockError = error.localizedDescription
        }
    }
}

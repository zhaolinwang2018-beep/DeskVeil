import SwiftUI
import AppKit

struct LiveStatusPageView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var liveMonitor: LiveStatusMonitor
    @State private var manualTab: Int = 0
    @State private var copiedFlag: Bool = false

    init(model: AppModel) {
        self.model = model
        self.liveMonitor = model.liveMonitor
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AI 实时进度")
                            .font(.system(size: 20, weight: .bold))
                        Text("纯本地零端口连接本机 AI 编程工具，锁屏时一眼分清运行中、等待审批或已完成。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("重新扫描") {
                        model.rescanTools()
                    }
                    .buttonStyle(.bordered)
                }

                // Master Switch + Privacy + Demo
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: Binding(
                        get: { model.liveStatusMasterEnabled },
                        set: { model.setLiveStatusMaster($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("自动接入本机 AI 编程工具")
                                .font(.system(size: 13, weight: .semibold))
                            Text("开启后自动备份原配置并接入已检测到的工具；关闭时自动清理写入项并清空缓存。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.hideTaskTitlesPrivacyMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("隐藏任务标题（隐私模式）")
                                .font(.system(size: 13, weight: .medium))
                            Text("锁屏仅显示工具名称、状态标签和耗时，不展示具体任务标题。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.approvalPopupEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("桌面审批悬浮弹窗")
                                .font(.system(size: 13, weight: .medium))
                            Text("未锁屏时，AI 工具请求审批会在右上角弹出毛玻璃卡片：Claude Code / Codex 支持直接点同意或拒绝，其他工具支持一键跳转对应窗口。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.completionPopupEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("任务完成悬浮提醒")
                                .font(.system(size: 13, weight: .medium))
                            Text("AI 工具完成任务或执行失败时，右上角弹出轻提醒卡片，点击「进入查看结果」一键切回对应软件（12 秒后自动收起）。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    HStack(spacing: 10) {
                        if liveMonitor.isSimulating {
                            Button("清除模拟状态") {
                                liveMonitor.clearSimulation()
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button("模拟任务状态") {
                                liveMonitor.startSimulation()
                            }
                            .buttonStyle(.bordered)
                        }

                        Button("预览锁屏效果") {
                            if liveMonitor.displayedRecords.isEmpty {
                                liveMonitor.startSimulation()
                            }
                            model.startLockPreview()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)

                        Button("测试审批弹窗") {
                            model.approvalCoordinator.triggerDemoPopup()
                        }
                        .buttonStyle(.bordered)

                        Button("测试完成弹窗") {
                            model.approvalCoordinator.triggerDemoCompletionPopup()
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Text(liveMonitor.isSimulating
                             ? "当前显示示例数据"
                             : "当前活跃任务：\(liveMonitor.records.count) 项")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Detected Tools List
                VStack(alignment: .leading, spacing: 10) {
                    Text("本机支持的 AI 编程工具")
                        .font(.system(size: 14, weight: .semibold))

                    ForEach(model.toolStatuses) { item in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(item.tool.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(item.state.badgeText)
                                        .font(.system(size: 10, weight: .medium))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(badgeColor(item.state).opacity(0.16), in: Capsule())
                                        .foregroundColor(badgeColor(item.state))
                                    Text(item.tool.integrationMethod)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                                Text(item.detail)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            switch item.state {
                            case .notInstalled:
                                EmptyView()
                            case .ready:
                                Button("接入") {
                                    model.toggleToolIntegration(item.tool, connect: true)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            case .connected:
                                Button("断开") {
                                    model.toggleToolIntegration(item.tool, connect: false)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            case .needsRepair:
                                Button("修复路径") {
                                    model.toggleToolIntegration(item.tool, connect: true)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.orange)
                                .controlSize(.small)
                            case .error:
                                Button("重试") {
                                    model.toggleToolIntegration(item.tool, connect: true)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Other Tools Manual Snippets (AI Prompt / MCP / CLI)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("接入其他 AI 工具或自定义脚本")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Picker("", selection: $manualTab) {
                            Text("AI 提示词").tag(0)
                            Text("MCP 配置").tag(1)
                            Text("命令行用法").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }

                    let snippet: String = {
                        switch manualTab {
                        case 0: return model.integrations.aiPromptSnippet
                        case 1: return model.integrations.mcpConfigSnippet
                        default: return model.integrations.cliUsageSnippet
                        }
                    }()

                    Text(snippet)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack {
                        Text("暴露纯本地 stdio 工具：update_lock_status 与 clear_lock_status，零端口、纯离线。")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(copiedFlag ? "已复制" : "复制") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(snippet, forType: .string)
                            copiedFlag = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedFlag = false
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(24)
        }
    }

    private func badgeColor(_ state: IntegrationState) -> Color {
        switch state {
        case .connected: return .green
        case .ready: return .cyan
        case .needsRepair: return .orange
        case .error: return .red
        case .notInstalled: return .secondary
        }
    }
}

struct PasswordPageView: View {
    @ObservedObject var model: AppModel
    @State private var currentPwd = ""
    @State private var newPwd = ""
    @State private var confirmPwd = ""
    @State private var formError: String?
    @State private var showResetSheet = false
    @State private var resetNewPwd = ""
    @State private var resetConfirmPwd = ""
    @State private var resetError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("密码与解锁")
                        .font(.system(size: 20, weight: .bold))
                    Text("管理静幕的独立应用解锁密码与 Touch ID 指纹解锁。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                // Touch ID Section
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: $model.touchIDEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Touch ID 指纹解锁", systemImage: "touchid")
                                .font(.system(size: 13, weight: .semibold))
                            Text(model.touchIDAvailability.descriptionText)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .disabled(!model.touchIDAvailability.isUsable)
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Password Form
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(model.hasPassword ? "更改应用密码" : "设置应用密码")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        if model.hasPassword {
                            Button("忘记密码？") {
                                resetNewPwd = ""
                                resetConfirmPwd = ""
                                resetError = nil
                                showResetSheet = true
                            }
                            .buttonStyle(.link)
                            .font(.system(size: 12))
                        }
                    }

                    if model.hasPassword {
                        NativeSecureField(placeholder: "当前密码", text: $currentPwd, onSubmit: savePassword)
                            .frame(height: 26)
                    }
                    NativeSecureField(placeholder: "新密码（至少 6 个字符）", text: $newPwd, onSubmit: savePassword)
                        .frame(height: 26)
                    NativeSecureField(placeholder: "确认新密码", text: $confirmPwd, onSubmit: savePassword)
                        .frame(height: 26)

                    if let formError {
                        Text(formError)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }

                    HStack {
                        Text("应用密码仅以加盐哈希形式保存在本机，用于解锁静幕。")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(model.hasPassword ? "保存新密码" : "设置密码") {
                            savePassword()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(24)
        }
        .sheet(isPresented: $showResetSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("通过 macOS 系统验证重置密码")
                    .font(.system(size: 16, weight: .bold))
                Text("点击重置后会弹出 macOS 系统身份验证（Touch ID 或系统密码），验证通过即可设置新密码。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                NativeSecureField(placeholder: "新密码（至少 6 个字符）", text: $resetNewPwd, autoFocus: true, onSubmit: performReset)
                    .frame(height: 26)
                NativeSecureField(placeholder: "确认新密码", text: $resetConfirmPwd, onSubmit: performReset)
                    .frame(height: 26)
                if let resetError {
                    Text(resetError)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                }
                HStack {
                    Spacer()
                    Button("取消") { showResetSheet = false }
                    Button("验证并重置") {
                        performReset()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(20)
            .frame(width: 380)
        }
    }

    private func savePassword() {
        formError = nil
        guard newPwd.count >= 6 else {
            formError = "密码至少需要 6 个字符。"
            return
        }
        guard newPwd == confirmPwd else {
            formError = "两次输入的新密码不一致。"
            return
        }
        do {
            if model.hasPassword {
                try model.changePassword(current: currentPwd, newPassword: newPwd)
            } else {
                try model.setInitialPassword(newPwd, andLock: false)
            }
            currentPwd = ""
            newPwd = ""
            confirmPwd = ""
        } catch {
            formError = error.localizedDescription
        }
    }

    private func performReset() {
        resetError = nil
        guard resetNewPwd.count >= 6 else {
            resetError = "新密码至少需要 6 个字符。"
            return
        }
        guard resetNewPwd == resetConfirmPwd else {
            resetError = "两次输入的密码不一致。"
            return
        }
        Task {
            do {
                try await model.resetPasswordAfterSystemAuth(newPassword: resetNewPwd)
                await MainActor.run {
                    showResetSheet = false
                }
            } catch {
                await MainActor.run {
                    resetError = error.localizedDescription
                }
            }
        }
    }
}

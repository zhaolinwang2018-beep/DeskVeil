import Foundation
import AppKit
import SwiftUI
import DeskVeilShared

struct ApprovalCardItem: Identifiable, Equatable {
    enum Kind: Equatable {
        case interactive(ApprovalRequest)
        case passive(LiveStatusRecord)
        case completion(LiveStatusRecord)
    }

    var id: String
    var tool: String
    var title: String
    var detail: String
    var sourceAppHint: String?
    var createdAt: Date
    var canDirectApprove: Bool
    var isFailed: Bool = false
    var kind: Kind
}

final class ApprovalToastPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ApprovalPopupCoordinator: ObservableObject {
    @Published private(set) var activeCards: [ApprovalCardItem] = []

    private var panel: NSPanel?
    private var pollTimer: Timer?
    private var heartbeatTimer: Timer?
    private var dismissedPassiveIDs: [String: Date] = [:]
    private var dismissedCompletionTimestamps: [String: Date] = [:]
    private var launchTimestamp: Date = Date()
    private var demoCards: [ApprovalCardItem] = []

    private weak var model: AppModel?

    func start(model: AppModel) {
        self.model = model
        try? ApprovalStorage.ensureDirectoryExists()
        writeHeartbeatNow()

        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.writeHeartbeatNow()
            }
        }

        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshCards()
            }
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        hidePanel()
        try? FileManager.default.removeItem(at: ApprovalStorage.heartbeatFileURL)
    }

    func writeHeartbeatNow() {
        guard let model else { return }
        ApprovalStorage.writeHeartbeat(
            DaemonHeartbeat(
                pid: ProcessInfo.processInfo.processIdentifier,
                isLocked: model.isLocked,
                approvalPopupEnabled: model.approvalPopupEnabled
            )
        )
    }

    func onLockStateChanged() {
        writeHeartbeatNow()
        refreshCards()
    }

    func triggerDemoPopup() {
        let req = ApprovalRequest(
            id: "demo-\(UUID().uuidString.prefix(6))",
            tool: "Claude Code",
            actionTitle: "调用 Bash",
            detail: "swift test --filter DeskVeilTests",
            sourceAppHint: "Apple_Terminal"
        )
        let card = ApprovalCardItem(
            id: req.id,
            tool: req.tool,
            title: req.actionTitle,
            detail: req.detail,
            sourceAppHint: req.sourceAppHint,
            createdAt: Date(),
            canDirectApprove: true,
            kind: .interactive(req)
        )
        demoCards = [card]
        refreshCards()
    }

    func triggerDemoCompletionPopup() {
        let rec = LiveStatusRecord(
            id: "demo-done-\(UUID().uuidString.prefix(6))",
            tool: "Codex",
            state: .done,
            summary: "已完成代码重构与打包验证",
            startedAt: Date().addingTimeInterval(-95),
            updatedAt: Date()
        )
        let card = ApprovalCardItem(
            id: rec.id,
            tool: rec.tool,
            title: "任务已完成",
            detail: rec.summary,
            sourceAppHint: nil,
            createdAt: Date(),
            canDirectApprove: false,
            isFailed: false,
            kind: .completion(rec)
        )
        demoCards = [card]
        refreshCards()
    }

    func refreshCards() {
        guard let model else { return }
        // Never show floating popups while locked or when both popup types are disabled
        guard !model.isLocked, (model.approvalPopupEnabled || model.completionPopupEnabled) else {
            if !activeCards.isEmpty {
                activeCards = []
            }
            hidePanel()
            return
        }

        let now = Date()
        var cards: [ApprovalCardItem] = []

        if model.approvalPopupEnabled {
            // 1. Synchronous PermissionRequest cards (Claude Code / Codex)
            let pendingRequests = ApprovalStorage.loadPendingRequests()
            for req in pendingRequests {
                cards.append(ApprovalCardItem(
                    id: "req-\(req.id)",
                    tool: req.tool,
                    title: req.actionTitle,
                    detail: req.detail,
                    sourceAppHint: req.sourceAppHint,
                    createdAt: req.createdAt,
                    canDirectApprove: true,
                    kind: .interactive(req)
                ))
            }

            // 2. Passive waiting records (Antigravity, Cursor, Gemini CLI, Codex Desktop, MCP, etc.)
            let interactiveTools = Set(pendingRequests.map { $0.tool.lowercased() })
            for rec in model.liveMonitor.records where rec.state == .waiting {
                if interactiveTools.contains(rec.tool.lowercased()) { continue }
                // Never pop up stale waiting records left over from before DeskVeil launched
                guard rec.updatedAt >= launchTimestamp else { continue }
                if let dismissedAt = dismissedPassiveIDs[rec.id], rec.updatedAt <= dismissedAt {
                    continue
                }
                let isQuestion = rec.summary.contains("向你提问")
                cards.append(ApprovalCardItem(
                    id: "live-\(rec.id)",
                    tool: rec.tool,
                    title: isQuestion ? "等待回复" : "等待审批",
                    detail: rec.summary,
                    sourceAppHint: nil,
                    createdAt: rec.updatedAt,
                    canDirectApprove: false,
                    kind: .passive(rec)
                ))
            }
        }

        // 3. Task completion / failure toast notifications (fresh within last 12s)
        if model.completionPopupEnabled {
            for rec in model.liveMonitor.records where rec.state == .done || rec.state == .failed {
                // Only show completions that occurred after DeskVeil launched and within the last 12 seconds
                guard rec.updatedAt >= launchTimestamp,
                      now.timeIntervalSince(rec.updatedAt) <= 12.0 else {
                    continue
                }
                if let dismissedAt = dismissedCompletionTimestamps[rec.id], rec.updatedAt <= dismissedAt {
                    continue
                }
                let failed = (rec.state == .failed)
                cards.append(ApprovalCardItem(
                    id: "done-\(rec.id)",
                    tool: rec.tool,
                    title: failed ? "执行失败" : "任务已完成",
                    detail: rec.summary,
                    sourceAppHint: nil,
                    createdAt: rec.updatedAt,
                    canDirectApprove: false,
                    isFailed: failed,
                    kind: .completion(rec)
                ))
            }
        }

        // 4. Demo cards (auto-expire demo completion after 12s)
        demoCards.removeAll { card in
            if case .completion = card.kind, now.timeIntervalSince(card.createdAt) > 12.0 {
                return true
            }
            return false
        }
        cards.append(contentsOf: demoCards)

        if cards != activeCards {
            activeCards = cards
        }

        if cards.isEmpty {
            hidePanel()
        } else {
            showOrUpdatePanel(cardCount: cards.count)
        }
    }

    func respond(to card: ApprovalCardItem, decision: ApprovalDecision) {
        if card.id.hasPrefix("demo-") {
            demoCards.removeAll { $0.id == card.id }
            switch decision {
            case .allow:
                model?.bannerNotice = "测试弹窗：已点击「同意」"
            case .deny:
                model?.bannerNotice = "测试弹窗：已点击「拒绝 / 关闭」"
            case .deferToApp:
                activateToolWindow(tool: card.tool, sourceHint: card.sourceAppHint)
            }
            refreshCards()
            return
        }

        switch card.kind {
        case .interactive(let req):
            try? ApprovalStorage.writeResponse(ApprovalResponse(id: req.id, decision: decision))
            if decision == .deferToApp {
                activateToolWindow(tool: card.tool, sourceHint: card.sourceAppHint)
            }
        case .passive(let rec):
            dismissedPassiveIDs[rec.id] = Date()
            if decision == .deferToApp {
                activateToolWindow(tool: card.tool, sourceHint: card.sourceAppHint)
            }
        case .completion(let rec):
            dismissedCompletionTimestamps[rec.id] = Date()
            if decision == .deferToApp {
                activateToolWindow(tool: card.tool, sourceHint: card.sourceAppHint)
            }
        }
        refreshCards()
    }

    func activateToolWindow(tool: String, sourceHint: String?) {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }

        // 1. Try explicit sourceAppHint (TERM_PROGRAM or bundle ID)
        if let hint = sourceHint?.lowercased(), !hint.isEmpty {
            let hintMap: [String: [String]] = [
                "apple_terminal": ["com.apple.terminal"],
                "iterm.app": ["com.googlecode.iterm2"],
                "warpterminal": ["dev.warp.warp-stable", "dev.warp.warp"],
                "ghostty": ["com.mitchellh.ghostty"],
                "vscode": ["com.microsoft.vscode"],
                "cursor": ["com.todesktop.230313mzl4w4u92"]
            ]
            let targetBundles = hintMap[hint] ?? [hint]
            if let match = running.first(where: { app in
                guard let bid = app.bundleIdentifier?.lowercased() else { return false }
                return targetBundles.contains(bid) || bid.contains(hint)
            }) {
                bringToFront(match)
                return
            }
        }

        // 2. Match by AI tool name (including IDE embedded terminals as fallback for CLI tools)
        let normalized = tool.lowercased()
        let candidateKeywords: [String]
        if normalized.contains("antigravity") {
            candidateKeywords = ["antigravity"]
        } else if normalized.contains("cursor") {
            candidateKeywords = ["cursor"]
        } else if normalized.contains("codex") {
            candidateKeywords = ["codex", "chatgpt", "iterm", "warp", "ghostty", "terminal", "intellij", "pycharm", "goland", "vscode", "antigravity"]
        } else if normalized.contains("claude") {
            candidateKeywords = ["claude", "iterm", "warp", "ghostty", "terminal", "intellij", "pycharm", "goland", "vscode", "antigravity"]
        } else if normalized.contains("windsurf") {
            candidateKeywords = ["windsurf"]
        } else if normalized.contains("trae") {
            candidateKeywords = ["trae"]
        } else if normalized.contains("kiro") {
            candidateKeywords = ["kiro"]
        } else if normalized.contains("codebuddy") {
            candidateKeywords = ["codebuddy", "code"]
        } else if normalized.contains("zed") {
            candidateKeywords = ["zed"]
        } else if normalized.contains("gemini") || normalized.contains("opencode") || normalized.contains("kimi") {
            candidateKeywords = ["iterm", "warp", "ghostty", "terminal", "intellij", "pycharm", "vscode", "antigravity"]
        } else {
            candidateKeywords = [normalized, "iterm", "warp", "terminal", "antigravity"]
        }

        for keyword in candidateKeywords {
            if let match = running.first(where: { app in
                let name = (app.localizedName ?? "").lowercased()
                let bid = (app.bundleIdentifier ?? "").lowercased()
                return name.contains(keyword) || bid.contains(keyword)
            }) {
                bringToFront(match)
                return
            }
        }

        // 3. Fallback: if Terminal.app isn't running yet, open it
        let terminalURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        if FileManager.default.fileExists(atPath: terminalURL.path) {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: terminalURL, configuration: cfg)
        }
    }

    private func bringToFront(_ app: NSRunningApplication) {
        app.unhide()
        if let bundleURL = app.bundleURL {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: cfg) { _, _ in
                DispatchQueue.main.async {
                    app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
                }
            }
        } else {
            app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        }
    }

    private func showOrUpdatePanel(cardCount: Int) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let width: CGFloat = 368
        let height: CGFloat = min(CGFloat(cardCount) * 144 + 16, 460)
        let margin: CGFloat = 18
        let visible = screen.visibleFrame
        let frame = NSRect(
            x: visible.maxX - width - margin,
            y: visible.maxY - height - margin,
            width: width,
            height: height
        )

        if let panel {
            panel.setFrame(frame, display: true, animate: true)
            panel.orderFrontRegardless()
            return
        }

        let newPanel = ApprovalToastPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.becomesKeyOnlyIfNeeded = true
        newPanel.level = .floating
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.hidesOnDeactivate = false
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        newPanel.contentView = NSHostingView(rootView: ApprovalToastStackView(coordinator: self))
        newPanel.orderFrontRegardless()
        self.panel = newPanel
    }

    private func hidePanel() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
    }
}

struct ApprovalToastStackView: View {
    @ObservedObject var coordinator: ApprovalPopupCoordinator

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            ForEach(coordinator.activeCards.prefix(3)) { card in
                ApprovalToastCardView(card: card) { decision in
                    coordinator.respond(to: card, decision: decision)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

struct ApprovalToastCardView: View {
    let card: ApprovalCardItem
    let onAction: (ApprovalDecision) -> Void

    private var isCompletionCard: Bool {
        if case .completion = card.kind { return true }
        return false
    }

    private var isQuestionCard: Bool {
        if case .passive = card.kind {
            return card.title == "等待回复" || card.detail.contains("向你提问")
        }
        return false
    }

    private var accentColor: Color {
        if isCompletionCard {
            return card.isFailed ? .red : .green
        }
        return isQuestionCard ? .cyan : .orange
    }

    private var headerTitle: String {
        if isCompletionCard {
            return card.isFailed ? "\(card.tool) 任务失败" : "\(card.tool) 工作已完成"
        }
        if isQuestionCard {
            return "\(card.tool) 向你提问"
        }
        return "\(card.tool) 需要审批"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: accentColor.opacity(0.8), radius: 4)

                Text(headerTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                Text(card.title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(accentColor.opacity(0.15), in: Capsule())

                Button {
                    onAction(.deferToApp)
                } label: {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("跳转到 \(card.tool) 窗口")
            }

            Text(card.detail)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 8) {
                if isCompletionCard {
                    Button {
                        onAction(.deferToApp)
                    } label: {
                        Label("进入查看结果", systemImage: "arrow.up.forward.app.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(card.isFailed ? .red : .green)
                    .controlSize(.small)

                    Button("关闭") {
                        onAction(.deny)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else if card.canDirectApprove {
                    Button {
                        onAction(.allow)
                    } label: {
                        Label("同意", systemImage: "checkmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.small)

                    Button {
                        onAction(.deny)
                    } label: {
                        Label("拒绝", systemImage: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .controlSize(.small)

                    Button("前往窗口") {
                        onAction(.deferToApp)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button {
                        onAction(.deferToApp)
                    } label: {
                        Label(isQuestionCard ? "前往回复" : "前往审批", systemImage: "arrow.up.forward.app.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isQuestionCard ? .cyan : .indigo)
                    .controlSize(.small)

                    Button("忽略") {
                        onAction(.deny)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.24), radius: 14, y: 6)
    }
}

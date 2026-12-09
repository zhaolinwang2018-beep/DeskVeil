import Foundation

enum LiveToolID: String, CaseIterable, Identifiable {
    case claudeCode = "claude_code"
    case codex = "codex"
    case antigravity = "antigravity"
    case cursor = "cursor"
    case geminiCLI = "gemini_cli"
    case openCode = "opencode"
    case kimiCode = "kimi_code"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .cursor: return "Cursor"
        case .geminiCLI: return "Gemini CLI"
        case .openCode: return "OpenCode"
        case .kimiCode: return "Kimi Code"
        }
    }

    var integrationMethod: String {
        switch self {
        case .claudeCode, .codex:
            return "Hooks + 审批直批"
        case .antigravity:
            return "Hooks + 本地 stdio MCP"
        default:
            return "本地 stdio MCP"
        }
    }
}

enum IntegrationState: Equatable {
    case notInstalled
    case ready
    case connected
    case needsRepair
    case error(String)

    var badgeText: String {
        switch self {
        case .notInstalled: return "未安装"
        case .ready: return "已检测到"
        case .connected: return "已接入"
        case .needsRepair: return "需更新路径"
        case .error: return "配置异常"
        }
    }
}

struct ToolIntegrationStatus: Identifiable, Equatable {
    var id: LiveToolID { tool }
    var tool: LiveToolID
    var state: IntegrationState
    var configPath: String
    var detail: String
}

final class LiveStatusIntegrations {
    static let markerComment = "deskveil-status"

    var helperBinaryPath: String {
        if let bundlePath = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("deskveil-status").path,
           FileManager.default.isExecutableFile(atPath: bundlePath) {
            return bundlePath
        }
        return "/Applications/DeskVeil.app/Contents/MacOS/deskveil-status"
    }

    var integrateGuidePath: String {
        if let path = Bundle.main.path(forResource: "integrate", ofType: "md") {
            return path
        }
        return "/Applications/DeskVeil.app/Contents/Resources/integrate.md"
    }

    func scanAll() -> [ToolIntegrationStatus] {
        LiveToolID.allCases.map { inspect(tool: $0) }
    }

    func inspect(tool: LiveToolID) -> ToolIntegrationStatus {
        let home = NSHomeDirectory()
        let fm = FileManager.default

        switch tool {
        case .claudeCode:
            let dir = "\(home)/.claude"
            let cfg = "\(dir)/settings.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Claude Code。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过原生 Hooks 自动上报脱敏状态。")

        case .codex:
            let dir = "\(home)/.codex"
            let cfg = "\(dir)/hooks.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Codex。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过 Codex Hooks 自动上报脱敏状态。")

        case .antigravity:
            let dir = "\(home)/.gemini/config"
            let cfg = "\(dir)/mcp_config.json"
            let hooksCfg = "\(dir)/hooks.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Antigravity。")
            }
            let mcpStatus = inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过原生 Hooks 与本地 MCP 自动上报运行与完成弹窗。")
            if mcpStatus.state == .connected {
                let hooksText = (try? String(contentsOfFile: hooksCfg, encoding: .utf8))?.replacingOccurrences(of: "\\/", with: "/") ?? ""
                if !hooksText.contains(helperBinaryPath) {
                    return ToolIntegrationStatus(tool: tool, state: .needsRepair, configPath: cfg, detail: "需要补充写入 Antigravity Hooks 以启用自动完成弹窗。")
                }
            }
            return mcpStatus

        case .cursor:
            let dir = "\(home)/.cursor"
            let cfg = "\(dir)/mcp.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Cursor。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过本地 stdio MCP 自动上报任务进度。")

        case .geminiCLI:
            let dir = "\(home)/.gemini"
            let cfg = "\(dir)/settings.json"
            guard fm.fileExists(atPath: cfg) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Gemini CLI。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过本地 stdio MCP 自动上报任务进度。")

        case .openCode:
            let dir = "\(home)/.config/opencode"
            let cfg = "\(dir)/opencode.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 OpenCode。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过本地 stdio MCP 自动上报任务进度。")

        case .kimiCode:
            let dir = "\(home)/.kimi"
            let cfg = "\(dir)/mcp.json"
            guard fm.fileExists(atPath: dir) else {
                return ToolIntegrationStatus(tool: tool, state: .notInstalled, configPath: cfg, detail: "当前 Mac 上未检测到 Kimi Code。")
            }
            return inspectJSONHookOrMCP(tool: tool, configPath: cfg, searchKey: "deskveil-status", detailReady: "支持通过本地 stdio MCP 自动上报任务进度。")
        }
    }

    private func inspectJSONHookOrMCP(
        tool: LiveToolID,
        configPath: String,
        searchKey: String,
        detailReady: String
    ) -> ToolIntegrationStatus {
        guard FileManager.default.fileExists(atPath: configPath) else {
            return ToolIntegrationStatus(tool: tool, state: .ready, configPath: configPath, detail: detailReady)
        }
        guard let text = try? String(contentsOfFile: configPath, encoding: .utf8) else {
            return ToolIntegrationStatus(tool: tool, state: .error("无法读取配置文件"), configPath: configPath, detail: "请检查文件权限。")
        }
        let normalizedText = text.replacingOccurrences(of: "\\/", with: "/")
        if normalizedText.contains(searchKey) {
            if normalizedText.contains(helperBinaryPath) {
                return ToolIntegrationStatus(tool: tool, state: .connected, configPath: configPath, detail: "已自动接入，锁屏时实时同步脱敏状态。")
            } else {
                return ToolIntegrationStatus(tool: tool, state: .needsRepair, configPath: configPath, detail: "检测到 DeskVeil.app 位置变动，将自动或点击更新路径。")
            }
        }
        return ToolIntegrationStatus(tool: tool, state: .ready, configPath: configPath, detail: detailReady)
    }

    func connect(tool: LiveToolID) throws {
        let status = inspect(tool: tool)
        guard status.state != .notInstalled else { return }

        switch tool {
        case .claudeCode, .codex:
            try patchHooksJSON(at: status.configPath, toolName: tool.displayName)
        case .antigravity:
            try patchMCPJSON(at: status.configPath)
            let hooksPath = "\(NSHomeDirectory())/.gemini/config/hooks.json"
            try patchAntigravityHooksJSON(at: hooksPath)
        case .cursor, .geminiCLI, .openCode, .kimiCode:
            try patchMCPJSON(at: status.configPath)
        }
    }

    func disconnect(tool: LiveToolID) throws {
        let status = inspect(tool: tool)
        guard FileManager.default.fileExists(atPath: status.configPath) else { return }

        switch tool {
        case .claudeCode, .codex:
            try removeHooksFromJSON(at: status.configPath)
        case .antigravity:
            try removeMCPFromJSON(at: status.configPath)
            let hooksPath = "\(NSHomeDirectory())/.gemini/config/hooks.json"
            if FileManager.default.fileExists(atPath: hooksPath) {
                try removeAntigravityHooksFromJSON(at: hooksPath)
            }
        case .cursor, .geminiCLI, .openCode, .kimiCode:
            try removeMCPFromJSON(at: status.configPath)
        }
    }

    func connectAllDetected() {
        for status in scanAll() where status.state == .ready || status.state == .needsRepair {
            try? connect(tool: status.tool)
        }
    }

    func repairOutdatedPathsIfNeeded() {
        for status in scanAll() where status.state == .needsRepair {
            try? connect(tool: status.tool)
        }
    }

    func disconnectAll() {
        for status in scanAll() where status.state == .connected || status.state == .needsRepair {
            try? disconnect(tool: status.tool)
        }
    }

    // MARK: - Safe JSON Patching (Non-destructive + Backup)

    private func backupIfNeeded(path: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return }
        let backup = path + ".deskveil.bak"
        try? fm.removeItem(atPath: backup)
        try? fm.copyItem(atPath: path, toPath: backup)
    }

    private func loadJSONObject(at path: String) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: path) else {
            return [:]
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        if data.isEmpty { return [:] }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "DeskVeil.Integration", code: 1, userInfo: [NSLocalizedDescriptionKey: "配置文件不是有效的 JSON 对象"])
        }
        return obj
    }

    private func saveJSONObject(_ obj: [String: Any], to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(
            withJSONObject: obj,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try data.write(to: url, options: .atomic)
    }

    private func hookCommand(state: String, summary: String, toolName: String) -> String {
        let bin = helperBinaryPath
        return "if [ -x \"\(bin)\" ]; then \"\(bin)\" \(state) \"\(summary)\" --tool \"\(toolName)\" --id \"\(toolName.lowercased())-session\" >/dev/null 2>&1 & fi"
    }

    private func approveHookCommand(toolName: String) -> String {
        let bin = helperBinaryPath
        return "if [ -x \"\(bin)\" ]; then \"\(bin)\" approve --tool \"\(toolName)\"; fi"
    }

    private func preToolHookCommand(toolName: String) -> String {
        let bin = helperBinaryPath
        return "if [ -x \"\(bin)\" ]; then \"\(bin)\" pre-tool --tool \"\(toolName)\"; fi"
    }

    private func patchHooksJSON(at path: String, toolName: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        var hooks = root["hooks"] as? [String: Any] ?? [:]

        let isCodex = toolName.lowercased().contains("codex")
        var mapping: [(event: String, command: String, timeout: Int?)] = [
            ("UserPromptSubmit", hookCommand(state: "running", summary: "思考与处理中", toolName: toolName), 5),
            ("PreToolUse", preToolHookCommand(toolName: toolName), 5),
            ("PermissionRequest", approveHookCommand(toolName: toolName), 95),
            ("Stop", hookCommand(state: "done", summary: "任务已完成", toolName: toolName), 5)
        ]
        if !isCodex {
            mapping.append(("Notification", hookCommand(state: "waiting", summary: "等待确认或审批", toolName: toolName), 5))
        } else {
            // Remove unsupported empty Notification key if previously written to Codex hooks.json
            if let notif = hooks["Notification"] as? [[String: Any]], notif.isEmpty {
                hooks.removeValue(forKey: "Notification")
            }
        }

        for item in mapping {
            var entries = hooks[item.event] as? [[String: Any]] ?? []
            // Remove previous DeskVeil entries first
            entries.removeAll { entry in
                if let subHooks = entry["hooks"] as? [[String: Any]] {
                    return subHooks.contains { ($0["command"] as? String)?.contains(Self.markerComment) == true }
                }
                return false
            }
            var hookDict: [String: Any] = [
                "type": "command",
                "command": item.command
            ]
            if let timeout = item.timeout {
                hookDict["timeout"] = timeout
            }
            let newEntry: [String: Any] = [
                "hooks": [hookDict]
            ]
            entries.append(newEntry)
            hooks[item.event] = entries
        }

        root["hooks"] = hooks
        try saveJSONObject(root, to: path)
    }

    private func removeHooksFromJSON(at path: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        guard var hooks = root["hooks"] as? [String: Any] else { return }

        for (event, val) in hooks {
            guard var entries = val as? [[String: Any]] else { continue }
            entries.removeAll { entry in
                if let subHooks = entry["hooks"] as? [[String: Any]] {
                    return subHooks.contains { ($0["command"] as? String)?.contains(Self.markerComment) == true }
                }
                return false
            }
            if entries.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = entries
            }
        }
        root["hooks"] = hooks
        try saveJSONObject(root, to: path)
    }

    private func patchMCPJSON(at path: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        servers["deskveil"] = [
            "command": helperBinaryPath,
            "args": ["mcp"]
        ]
        root["mcpServers"] = servers
        try saveJSONObject(root, to: path)
    }

    private func removeMCPFromJSON(at path: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        guard var servers = root["mcpServers"] as? [String: Any] else { return }
        servers.removeValue(forKey: "deskveil")
        root["mcpServers"] = servers
        try saveJSONObject(root, to: path)
    }

    private func patchAntigravityHooksJSON(at path: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        let bin = helperBinaryPath
        let preCmd = "if [ -x \"\(bin)\" ]; then \"\(bin)\" running \"思考与处理中\" --tool \"Antigravity\" --id \"antigravity-session\" >/dev/null 2>&1 & fi; printf '{}'"
        let preToolQuestionCmd = "if [ -x \"\(bin)\" ]; then \"\(bin)\" pre-tool --tool \"Antigravity\" --json-out; else printf '{\"decision\":\"allow\"}'; fi"
        let stopCmd = "if [ -x \"\(bin)\" ]; then \"\(bin)\" done \"本轮任务已完成\" --tool \"Antigravity\" --id \"antigravity-session\" >/dev/null 2>&1 & fi; printf '{}'"

        root["deskveil-live-status"] = [
            "enabled": true,
            "PreInvocation": [
                [
                    "type": "command",
                    "command": preCmd,
                    "timeout": 5
                ]
            ],
            "PreToolUse": [
                [
                    "matcher": "ask_question|request_user_input",
                    "hooks": [
                        [
                            "type": "command",
                            "command": preToolQuestionCmd,
                            "timeout": 5
                        ]
                    ]
                ]
            ],
            "Stop": [
                [
                    "type": "command",
                    "command": stopCmd,
                    "timeout": 5
                ]
            ]
        ]
        try saveJSONObject(root, to: path)
    }

    private func removeAntigravityHooksFromJSON(at path: String) throws {
        backupIfNeeded(path: path)
        var root = try loadJSONObject(at: path)
        root.removeValue(forKey: "deskveil-live-status")
        try saveJSONObject(root, to: path)
    }

    // MARK: - Copyable Snippets for Other Tools

    var aiPromptSnippet: String {
        "请阅读 \(integrateGuidePath)，将当前 AI 编程工具接入 DeskVeil（静幕）的锁屏实时进度。"
    }

    var mcpConfigSnippet: String {
        """
        {
          "mcpServers": {
            "deskveil": {
              "command": "\(helperBinaryPath)",
              "args": ["mcp"]
            }
          }
        }
        """
    }

    var cliUsageSnippet: String {
        """
        "\(helperBinaryPath)" running "正在构建项目" --id "build"
        "\(helperBinaryPath)" waiting "等待审批" --id "build"
        "\(helperBinaryPath)" done "构建完成" --id "build"
        "\(helperBinaryPath)" clear --id "build"
        """
    }
}

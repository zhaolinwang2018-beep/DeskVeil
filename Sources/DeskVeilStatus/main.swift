import Foundation
import DeskVeilShared

// MARK: - CLI & Local Stdio MCP Helper (`deskveil-status`)

@main
struct DeskVeilStatusCLI {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let subcommand = args.first else {
            printUsage()
            exit(0)
        }

        switch subcommand.lowercased() {
        case "mcp":
            runMCPServer()
        case "approve":
            handleApprove(rest: Array(args.dropFirst()))
        case "pre-tool":
            handlePreTool(rest: Array(args.dropFirst()))
        case "running", "waiting", "done", "fail", "failed":
            handleStateUpdate(command: subcommand.lowercased(), rest: Array(args.dropFirst()))
        case "clear":
            handleClear(rest: Array(args.dropFirst()))
        case "list":
            handleList()
        case "-h", "--help", "help":
            printUsage()
        default:
            fputs("Unknown command: \(subcommand)\n", stderr)
            printUsage()
            exit(1)
        }
    }

    private static func printUsage() {
        let text = """
        deskveil-status — DeskVeil (静幕) Lock Screen Live Status Helper

        Usage:
          deskveil-status running "<summary>" [--id <session-id>] [--tool <tool-name>]
          deskveil-status waiting "<summary>" [--id <session-id>] [--tool <tool-name>]
          deskveil-status done "<summary>"    [--id <session-id>] [--tool <tool-name>]
          deskveil-status fail "<summary>"    [--id <session-id>] [--tool <tool-name>]
          deskveil-status clear               [--id <session-id>]
          deskveil-status approve             [--tool <tool-name>] [--timeout <sec>]
          deskveil-status list
          deskveil-status mcp                 Start local stdio MCP server
        """
        print(text)
    }

    private static func parseFlags(_ args: [String]) -> (positional: [String], id: String?, tool: String?) {
        var positional: [String] = []
        var id: String?
        var tool: String?
        var i = 0
        while i < args.count {
            let arg = args[i]
            if arg == "--id", i + 1 < args.count {
                id = args[i + 1]
                i += 2
            } else if arg == "--tool", i + 1 < args.count {
                tool = args[i + 1]
                i += 2
            } else if arg.hasPrefix("--id=") {
                id = String(arg.dropFirst("--id=".count))
                i += 1
            } else if arg.hasPrefix("--tool=") {
                tool = String(arg.dropFirst("--tool=".count))
                i += 1
            } else {
                positional.append(arg)
                i += 1
            }
        }
        return (positional, id, tool)
    }

    private static func handleStateUpdate(command: String, rest: [String]) {
        let parsed = parseFlags(rest)
        let state: LiveTaskState = {
            switch command {
            case "running": return .running
            case "waiting": return .waiting
            case "done": return .done
            default: return .failed
            }
        }()

        let defaultSummary: String = {
            switch state {
            case .running: return "正在处理任务"
            case .waiting: return "等待确认"
            case .done: return "已完成"
            case .failed: return "执行失败"
            }
        }()

        let summary = parsed.positional.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let taskId = parsed.id ?? ProcessInfo.processInfo.environment["DESKVEIL_TASK_ID"] ?? "default"
        let toolName = parsed.tool ?? ProcessInfo.processInfo.environment["DESKVEIL_TOOL"] ?? "AI Agent"

        do {
            _ = try LiveStatusStorage.write(
                id: taskId,
                tool: toolName,
                state: state,
                summary: summary.isEmpty ? defaultSummary : summary
            )
        } catch {
            fputs("deskveil-status error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func handleClear(rest: [String]) {
        let parsed = parseFlags(rest)
        do {
            try LiveStatusStorage.clear(id: parsed.id)
        } catch {
            fputs("deskveil-status error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func handleList() {
        let records = LiveStatusStorage.loadAll()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(records), let json = String(data: data, encoding: .utf8) {
            print(json)
        } else {
            print("[]")
        }
    }

    // MARK: - Synchronous PermissionRequest Hook Approval (`deskveil-status approve`)

    private static func handleApprove(rest: [String]) {
        let parsed = parseFlags(rest)
        let toolName = parsed.tool ?? ProcessInfo.processInfo.environment["DESKVEIL_TOOL"] ?? "AI Agent"

        // Read optional hook JSON from stdin (Claude Code / Codex PermissionRequest payload)
        var actionTitle = "请求操作审批"
        var detail = "等待你的确认"
        var sessionId = parsed.id ?? "\(toolName.lowercased())-session"

        if isatty(STDIN_FILENO) == 0 {
            let stdinData = FileHandle.standardInput.readDataToEndOfFile()
            if !stdinData.isEmpty,
               let obj = try? JSONSerialization.jsonObject(with: stdinData) as? [String: Any] {
                if let sid = obj["session_id"] as? String, !sid.isEmpty {
                    sessionId = sid
                }
                if let tn = obj["tool_name"] as? String, !tn.isEmpty {
                    actionTitle = "调用 \(tn)"
                }
                if let input = obj["tool_input"] as? [String: Any] {
                    if let cmd = input["command"] as? String, !cmd.isEmpty {
                        detail = String(cmd.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90))
                    } else if let fp = (input["file_path"] as? String) ?? (input["path"] as? String), !fp.isEmpty {
                        detail = URL(fileURLWithPath: fp).lastPathComponent
                    } else if let desc = input["description"] as? String, !desc.isEmpty {
                        detail = String(desc.prefix(90))
                    }
                } else if let msg = obj["message"] as? String, !msg.isEmpty {
                    detail = String(msg.prefix(90))
                }
            }
        }

        // Always update lock-screen live status to waiting
        _ = try? LiveStatusStorage.write(id: sessionId, tool: toolName, state: .waiting, summary: actionTitle)

        // Never block if DeskVeil isn't running, is locked, or popup is disabled
        guard ApprovalStorage.isDaemonReadyForPopup() else {
            exit(0)
        }

        let termHint = ProcessInfo.processInfo.environment["TERM_PROGRAM"]
            ?? ProcessInfo.processInfo.environment["__CFBundleIdentifier"]

        let request = ApprovalRequest(
            tool: toolName,
            actionTitle: actionTitle,
            detail: detail,
            sourceAppHint: termHint
        )

        do {
            try ApprovalStorage.writeRequest(request)
        } catch {
            exit(0)
        }

        defer {
            ApprovalStorage.cleanup(id: request.id)
        }

        let isCodex = toolName.lowercased().contains("codex")
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline {
            if let response = ApprovalStorage.readResponse(for: request.id) {
                switch response.decision {
                case .allow:
                    _ = try? LiveStatusStorage.write(id: sessionId, tool: toolName, state: .running, summary: "已同意 · 继续执行")
                    let out: [String: Any]
                    if isCodex {
                        out = [
                            "hookSpecificOutput": [
                                "hookEventName": "PermissionRequest",
                                "permissionDecision": "allow",
                                "permissionDecisionReason": "用户在 DeskVeil 弹窗中同意了此操作"
                            ]
                        ]
                    } else {
                        out = [
                            "hookSpecificOutput": [
                                "hookEventName": "PermissionRequest",
                                "decision": [
                                    "behavior": "allow"
                                ]
                            ]
                        ]
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: out),
                       let str = String(data: data, encoding: .utf8) {
                        print(str)
                        fflush(stdout)
                    }
                    exit(0)

                case .deny:
                    _ = try? LiveStatusStorage.write(id: sessionId, tool: toolName, state: .failed, summary: "已拒绝审批")
                    let out: [String: Any]
                    if isCodex {
                        out = [
                            "hookSpecificOutput": [
                                "hookEventName": "PermissionRequest",
                                "permissionDecision": "deny",
                                "permissionDecisionReason": "用户在 DeskVeil 弹窗中拒绝了此操作"
                            ]
                        ]
                    } else {
                        out = [
                            "hookSpecificOutput": [
                                "hookEventName": "PermissionRequest",
                                "decision": [
                                    "behavior": "deny",
                                    "message": "用户在 DeskVeil 弹窗中拒绝了此操作"
                                ]
                            ]
                        ]
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: out),
                       let str = String(data: data, encoding: .utf8) {
                        print(str)
                        fflush(stdout)
                    }
                    exit(0)

                case .deferToApp:
                    exit(0)
                }
            }

            // If DeskVeil locked or exited while waiting, defer immediately
            if !ApprovalStorage.isDaemonReadyForPopup() {
                exit(0)
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        exit(0)
    }

    // MARK: - Fast PreToolUse Hook (`deskveil-status pre-tool`)
    // Detects question/clarification tools (request_user_input, AskUserQuestion, ask_question)
    // and reports `.waiting` so DeskVeil pops up a "向你提问 · 前往回复" floating card.

    private static func handlePreTool(rest: [String]) {
        let parsed = parseFlags(rest)
        let emitEmptyJSON = rest.contains("--json-out")
        let toolDisplayName = parsed.tool ?? ProcessInfo.processInfo.environment["DESKVEIL_TOOL"] ?? "AI Agent"

        var sessionId = parsed.id ?? "\(toolDisplayName.lowercased())-session"
        var invokedTool = ""
        var questionPreview = ""

        if isatty(STDIN_FILENO) == 0 {
            let stdinData = FileHandle.standardInput.readDataToEndOfFile()
            if !stdinData.isEmpty,
               let obj = try? JSONSerialization.jsonObject(with: stdinData) as? [String: Any] {
                if let sid = (obj["session_id"] as? String) ?? (obj["conversationId"] as? String), !sid.isEmpty {
                    sessionId = sid
                }
                if let tn = obj["tool_name"] as? String {
                    invokedTool = tn
                } else if let tc = obj["toolCall"] as? [String: Any], let tn = tc["name"] as? String {
                    invokedTool = tn
                }

                let inputDict = (obj["tool_input"] as? [String: Any])
                    ?? ((obj["toolCall"] as? [String: Any])?["args"] as? [String: Any])
                if let inputDict {
                    if let questions = inputDict["questions"] as? [[String: Any]],
                       let firstQ = questions.first?["question"] as? String, !firstQ.isEmpty {
                        questionPreview = firstQ
                    } else if let q = (inputDict["question"] as? String)
                                ?? (inputDict["prompt"] as? String)
                                ?? (inputDict["message"] as? String), !q.isEmpty {
                        questionPreview = q
                    }
                }
            }
        }

        let lowerTool = invokedTool.lowercased()
        let isQuestionTool = lowerTool.contains("request_user_input")
            || lowerTool.contains("ask_question")
            || lowerTool.contains("askuserquestion")
            || lowerTool.contains("ask_user")
            || lowerTool.contains("elicit")

        if isQuestionTool {
            let summary = questionPreview.isEmpty ? "向你提问，等待回复" : "向你提问：\(questionPreview)"
            _ = try? LiveStatusStorage.write(id: sessionId, tool: toolDisplayName, state: .waiting, summary: summary)
        } else {
            let summary = invokedTool.isEmpty ? "正在调用工具" : "正在使用 \(invokedTool)"
            _ = try? LiveStatusStorage.write(id: sessionId, tool: toolDisplayName, state: .running, summary: summary)
        }

        if emitEmptyJSON {
            print("{\"decision\":\"allow\"}")
            fflush(stdout)
        }
        exit(0)
    }

    // MARK: - Local Stdio MCP Server (JSON-RPC 2.0, newline-delimited)

    private static func runMCPServer() {
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let data = trimmed.data(using: .utf8),
                  let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            let method = req["method"] as? String ?? ""
            let id = req["id"]

            // Notifications have no id and require no response
            if id == nil {
                continue
            }

            let response: [String: Any]
            switch method {
            case "initialize":
                response = [
                    "jsonrpc": "2.0",
                    "id": id!,
                    "result": [
                        "protocolVersion": "2024-11-05",
                        "capabilities": [
                            "tools": [:]
                        ],
                        "serverInfo": [
                            "name": "deskveil-status",
                            "version": "1.0.0"
                        ]
                    ]
                ]

            case "ping":
                response = [
                    "jsonrpc": "2.0",
                    "id": id!,
                    "result": [:]
                ]

            case "tools/list":
                response = [
                    "jsonrpc": "2.0",
                    "id": id!,
                    "result": [
                        "tools": [
                            [
                                "name": "update_lock_status",
                                "description": "Update live AI task progress shown on the DeskVeil macOS lock screen.",
                                "inputSchema": [
                                    "type": "object",
                                    "properties": [
                                        "state": [
                                            "type": "string",
                                            "enum": ["running", "waiting", "done", "failed"],
                                            "description": "Current task state"
                                        ],
                                        "summary": [
                                            "type": "string",
                                            "description": "Short privacy-safe task title (max 44 chars, no secrets or full paths)"
                                        ],
                                        "task_id": [
                                            "type": "string",
                                            "description": "Stable session or task identifier"
                                        ],
                                        "tool": [
                                            "type": "string",
                                            "description": "Optional AI tool display name (e.g. Cursor, Codex, Claude Code)"
                                        ]
                                    ],
                                    "required": ["state"]
                                ]
                            ],
                            [
                                "name": "clear_lock_status",
                                "description": "Remove one task or all tasks from the DeskVeil lock screen.",
                                "inputSchema": [
                                    "type": "object",
                                    "properties": [
                                        "task_id": [
                                            "type": "string",
                                            "description": "Optional task_id to remove; omit to clear all"
                                        ]
                                    ]
                                ]
                            ]
                        ]
                    ]
                ]

            case "tools/call":
                let params = req["params"] as? [String: Any] ?? [:]
                let toolName = params["name"] as? String ?? ""
                let arguments = params["arguments"] as? [String: Any] ?? [:]
                response = handleMCPToolCall(id: id!, name: toolName, arguments: arguments)

            default:
                response = [
                    "jsonrpc": "2.0",
                    "id": id!,
                    "error": [
                        "code": -32601,
                        "message": "Method not found: \(method)"
                    ]
                ]
            }

            if let outData = try? JSONSerialization.data(withJSONObject: response),
               let outStr = String(data: outData, encoding: .utf8) {
                print(outStr)
                fflush(stdout)
            }
        }
    }

    private static func handleMCPToolCall(id: Any, name: String, arguments: [String: Any]) -> [String: Any] {
        switch name {
        case "update_lock_status":
            let stateRaw = (arguments["state"] as? String ?? "running").lowercased()
            let state = LiveTaskState(rawValue: stateRaw) ?? (stateRaw == "fail" ? .failed : .running)
            let summary = (arguments["summary"] as? String) ?? state.displayName
            let taskId = (arguments["task_id"] as? String) ?? "mcp-default"
            let tool = (arguments["tool"] as? String) ?? "MCP Agent"
            do {
                let record = try LiveStatusStorage.write(id: taskId, tool: tool, state: state, summary: summary)
                return [
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": [
                        "content": [
                            [
                                "type": "text",
                                "text": "Updated DeskVeil lock status: [\(record.state.rawValue)] \(record.summary) (id: \(record.id))"
                            ]
                        ]
                    ]
                ]
            } catch {
                return [
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": [
                        "isError": true,
                        "content": [["type": "text", "text": "Failed to update status: \(error.localizedDescription)"]]
                    ]
                ]
            }

        case "clear_lock_status":
            let taskId = arguments["task_id"] as? String
            do {
                try LiveStatusStorage.clear(id: taskId)
                return [
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": [
                        "content": [
                            ["type": "text", "text": taskId == nil ? "Cleared all DeskVeil lock statuses." : "Cleared DeskVeil lock status for \(taskId!)."]
                        ]
                    ]
                ]
            } catch {
                return [
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": [
                        "isError": true,
                        "content": [["type": "text", "text": "Failed to clear status: \(error.localizedDescription)"]]
                    ]
                ]
            }

        default:
            return [
                "jsonrpc": "2.0",
                "id": id,
                "error": [
                    "code": -32602,
                    "message": "Unknown tool: \(name)"
                ]
            ]
        }
    }
}

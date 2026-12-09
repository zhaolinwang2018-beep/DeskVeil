import Foundation

public enum LiveTaskState: String, Codable, CaseIterable, Sendable {
    case running
    case waiting
    case done
    case failed

    public var displayName: String {
        switch self {
        case .running: return "运行中"
        case .waiting: return "等待审批"
        case .done: return "已完成"
        case .failed: return "执行失败"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .waiting: return 0
        case .running: return 1
        case .failed: return 2
        case .done: return 3
        }
    }
}

public struct LiveStatusRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var tool: String
    public var state: LiveTaskState
    public var summary: String
    public var startedAt: Date
    public var updatedAt: Date

    public init(
        id: String,
        tool: String,
        state: LiveTaskState,
        summary: String,
        startedAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.tool = tool
        self.state = state
        self.summary = LiveStatusStorage.sanitizeSummary(summary)
        self.startedAt = startedAt
        self.updatedAt = updatedAt
    }
}

public enum LiveStatusStorage {
    public static let bundleIdentifier = "local.deskveil.app"

    public static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(bundleIdentifier, isDirectory: true)
    }

    public static var liveStatusDirectory: URL {
        appSupportDirectory.appendingPathComponent("live-status", isDirectory: true)
    }

    public static func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(
            at: liveStatusDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    public static func sanitizeSummary(_ raw: String) -> String {
        let trimmed = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 44 {
            return trimmed
        }
        return String(trimmed.prefix(43)) + "…"
    }

    public static func sanitizedFilename(for id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = id.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let stem = String(cleaned).prefix(64)
        return (stem.isEmpty ? "default" : String(stem)) + ".json"
    }

    public static func fileURL(for id: String) -> URL {
        liveStatusDirectory.appendingPathComponent(sanitizedFilename(for: id))
    }

    public static func write(
        id: String,
        tool: String,
        state: LiveTaskState,
        summary: String
    ) throws -> LiveStatusRecord {
        try ensureDirectoryExists()
        let url = fileURL(for: id)
        let now = Date()
        var startedAt = now
        if let existing = readRecord(at: url), existing.state == .running || existing.state == .waiting {
            startedAt = existing.startedAt
        }
        let record = LiveStatusRecord(
            id: id,
            tool: tool.isEmpty ? "AI Agent" : tool,
            state: state,
            summary: summary,
            startedAt: startedAt,
            updatedAt: now
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(record)
        try data.write(to: url, options: .atomic)
        return record
    }

    public static func clear(id: String?) throws {
        guard FileManager.default.fileExists(atPath: liveStatusDirectory.path) else { return }
        if let id, !id.isEmpty {
            let url = fileURL(for: id)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        } else {
            let files = try FileManager.default.contentsOfDirectory(
                at: liveStatusDirectory,
                includingPropertiesForKeys: nil
            )
            for file in files where file.pathExtension == "json" {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    public static func readRecord(at url: URL) -> LiveStatusRecord? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LiveStatusRecord.self, from: data)
    }

    public static func loadAll(pruneDoneAfter seconds: TimeInterval = 3600) -> [LiveStatusRecord] {
        guard FileManager.default.fileExists(atPath: liveStatusDirectory.path),
              let files = try? FileManager.default.contentsOfDirectory(
                at: liveStatusDirectory,
                includingPropertiesForKeys: nil
              ) else {
            return []
        }
        let now = Date()
        var records: [LiveStatusRecord] = []
        for file in files where file.pathExtension == "json" {
            guard let record = readRecord(at: file) else { continue }
            if (record.state == .done || record.state == .failed),
               now.timeIntervalSince(record.updatedAt) > seconds {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            records.append(record)
        }
        return records.sorted { lhs, rhs in
            if lhs.state.sortPriority != rhs.state.sortPriority {
                return lhs.state.sortPriority < rhs.state.sortPriority
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }
}

// MARK: - Daemon Heartbeat & Interactive Approval Protocol

public struct DaemonHeartbeat: Codable, Sendable {
    public var pid: Int32
    public var isLocked: Bool
    public var approvalPopupEnabled: Bool
    public var updatedAt: Date

    public init(pid: Int32, isLocked: Bool, approvalPopupEnabled: Bool, updatedAt: Date = Date()) {
        self.pid = pid
        self.isLocked = isLocked
        self.approvalPopupEnabled = approvalPopupEnabled
        self.updatedAt = updatedAt
    }
}

public enum ApprovalDecision: String, Codable, Sendable {
    case allow
    case deny
    case deferToApp
}

public struct ApprovalRequest: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var tool: String
    public var actionTitle: String
    public var detail: String
    public var sourceAppHint: String?
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        tool: String,
        actionTitle: String,
        detail: String,
        sourceAppHint: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.tool = tool
        self.actionTitle = actionTitle
        self.detail = detail
        self.sourceAppHint = sourceAppHint
        self.createdAt = createdAt
    }
}

public struct ApprovalResponse: Codable, Sendable {
    public var id: String
    public var decision: ApprovalDecision
    public var respondedAt: Date

    public init(id: String, decision: ApprovalDecision, respondedAt: Date = Date()) {
        self.id = id
        self.decision = decision
        self.respondedAt = respondedAt
    }
}

public enum ApprovalStorage {
    public static var approvalsDirectory: URL {
        LiveStatusStorage.appSupportDirectory.appendingPathComponent("approvals", isDirectory: true)
    }

    public static var heartbeatFileURL: URL {
        LiveStatusStorage.appSupportDirectory.appendingPathComponent("daemon.json")
    }

    public static func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(
            at: approvalsDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    public static func writeHeartbeat(_ heartbeat: DaemonHeartbeat) {
        try? FileManager.default.createDirectory(
            at: LiveStatusStorage.appSupportDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(heartbeat) {
            try? data.write(to: heartbeatFileURL, options: .atomic)
        }
    }

    public static func readHeartbeat() -> DaemonHeartbeat? {
        guard let data = try? Data(contentsOf: heartbeatFileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DaemonHeartbeat.self, from: data)
    }

    public static func isDaemonReadyForPopup() -> Bool {
        guard let hb = readHeartbeat() else { return false }
        guard hb.approvalPopupEnabled, !hb.isLocked else { return false }
        guard Date().timeIntervalSince(hb.updatedAt) < 15 else { return false }
        return kill(hb.pid, 0) == 0
    }

    public static func requestURL(for id: String) -> URL {
        approvalsDirectory.appendingPathComponent("\(LiveStatusStorage.sanitizedFilename(for: id)).request")
    }

    public static func responseURL(for id: String) -> URL {
        approvalsDirectory.appendingPathComponent("\(LiveStatusStorage.sanitizedFilename(for: id)).response")
    }

    public static func writeRequest(_ req: ApprovalRequest) throws {
        try ensureDirectoryExists()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(req)
        try data.write(to: requestURL(for: req.id), options: .atomic)
    }

    public static func writeResponse(_ resp: ApprovalResponse) throws {
        try ensureDirectoryExists()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(resp)
        try data.write(to: responseURL(for: resp.id), options: .atomic)
        try? FileManager.default.removeItem(at: requestURL(for: resp.id))
    }

    public static func readResponse(for id: String) -> ApprovalResponse? {
        let url = responseURL(for: id)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ApprovalResponse.self, from: data)
    }

    public static func cleanup(id: String) {
        try? FileManager.default.removeItem(at: requestURL(for: id))
        try? FileManager.default.removeItem(at: responseURL(for: id))
    }

    public static func loadPendingRequests(maxAge: TimeInterval = 120) -> [ApprovalRequest] {
        guard FileManager.default.fileExists(atPath: approvalsDirectory.path),
              let files = try? FileManager.default.contentsOfDirectory(
                at: approvalsDirectory,
                includingPropertiesForKeys: nil
              ) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let now = Date()
        var results: [ApprovalRequest] = []
        for file in files where file.pathExtension == "request" {
            guard let data = try? Data(contentsOf: file),
                  let req = try? decoder.decode(ApprovalRequest.self, from: data) else {
                continue
            }
            if now.timeIntervalSince(req.createdAt) > maxAge {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            results.append(req)
        }
        return results.sorted { $0.createdAt > $1.createdAt }
    }
}


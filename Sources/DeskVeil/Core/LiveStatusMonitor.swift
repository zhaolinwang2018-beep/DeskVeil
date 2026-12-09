import Foundation
import SQLite3
import DeskVeilShared

/// Lightweight read-only observer for Codex Desktop (`~/.codex/logs_2.sqlite`).
/// Codex Desktop's app-server does not always invoke `~/.codex/hooks.json`,
/// so watching its local SQLite event log guarantees reliable `running`, `waiting`,
/// and `done` (completion popup) notifications with < 1ms overhead.
final class CodexDesktopLogWatcher {
    private let dbPath: String
    private var lastSeenID: Int64 = 0
    private var initialized = false
    private var inActiveTurn = false
    private var isWaitingForApproval = false
    private let queue = DispatchQueue(label: "local.deskveil.codex-log-watcher", qos: .utility)

    init() {
        self.dbPath = "\(NSHomeDirectory())/.codex/logs_2.sqlite"
    }

    func poll(onUpdate: @escaping () -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            guard FileManager.default.fileExists(atPath: self.dbPath) else { return }

            var db: OpaquePointer?
            let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
            guard sqlite3_open_v2(self.dbPath, &db, flags, nil) == SQLITE_OK, let db else {
                if let db { sqlite3_close(db) }
                return
            }
            defer { sqlite3_close(db) }
            sqlite3_busy_timeout(db, 100)

            if !self.initialized {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT COALESCE(MAX(id), 0) FROM logs;", -1, &stmt, nil) == SQLITE_OK {
                    if sqlite3_step(stmt) == SQLITE_ROW {
                        self.lastSeenID = sqlite3_column_int64(stmt, 0)
                    }
                }
                sqlite3_finalize(stmt)
                self.initialized = true
                return
            }

            let sql = """
            SELECT id, feedback_log_body
            FROM logs
            WHERE id > ?
              AND (
                (target = 'codex_app_server::outgoing_message' AND (
                  feedback_log_body LIKE '%turn/started%'
                  OR feedback_log_body LIKE '%turn/completed%'
                  OR feedback_log_body LIKE '%thread/status/changed%'
                  OR feedback_log_body LIKE '%requestUserInput%'
                  OR feedback_log_body LIKE '%requestApproval%'
                ))
                OR (target = 'codex_core::stream_events_utils' AND (
                  feedback_log_body LIKE '%request_user_input%'
                ))
              )
            ORDER BY id ASC
            LIMIT 40;
            """

            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
                return
            }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int64(stmt, 1, self.lastSeenID)

            var events: [String] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                let rowID = sqlite3_column_int64(stmt, 0)
                if rowID > self.lastSeenID {
                    self.lastSeenID = rowID
                }
                if let cStr = sqlite3_column_text(stmt, 1) {
                    events.append(String(cString: cStr))
                }
            }

            guard !events.isEmpty else { return }

            var didChange = false
            for (idx, body) in events.enumerated() {
                if body.contains("turn/completed") {
                    self.inActiveTurn = false
                    self.isWaitingForApproval = false
                    _ = try? LiveStatusStorage.write(
                        id: "codex-desktop",
                        tool: "Codex",
                        state: .done,
                        summary: "本轮任务已完成"
                    )
                    didChange = true
                } else if body.contains("turn/started") {
                    self.inActiveTurn = true
                    self.isWaitingForApproval = false
                    _ = try? LiveStatusStorage.write(
                        id: "codex-desktop",
                        tool: "Codex",
                        state: .running,
                        summary: "正在处理任务"
                    )
                    didChange = true
                } else if body.contains("requestUserInput") || body.contains("request_user_input") {
                    self.inActiveTurn = true
                    self.isWaitingForApproval = true
                    _ = try? LiveStatusStorage.write(
                        id: "codex-desktop",
                        tool: "Codex",
                        state: .waiting,
                        summary: "向你提问，等待回复"
                    )
                    didChange = true
                } else if body.contains("requestApproval") {
                    self.inActiveTurn = true
                    self.isWaitingForApproval = true
                    _ = try? LiveStatusStorage.write(
                        id: "codex-desktop",
                        tool: "Codex",
                        state: .waiting,
                        summary: "请求操作审批"
                    )
                    didChange = true
                } else if body.contains("thread/status/changed") {
                    // A thread/status/changed paired with an immediately following turn/started or
                    // turn/completed in the same batch is a normal turn lifecycle transition.
                    let nextBody = (idx + 1 < events.count) ? events[idx + 1] : ""
                    if nextBody.contains("turn/started") || nextBody.contains("turn/completed") {
                        continue
                    }
                    // Standalone mid-turn thread/status/changed means Codex Desktop entered or left
                    // an approval / permission gate (e.g. internet access or command confirmation).
                    if self.inActiveTurn {
                        if !self.isWaitingForApproval {
                            self.isWaitingForApproval = true
                            _ = try? LiveStatusStorage.write(
                                id: "codex-desktop",
                                tool: "Codex",
                                state: .waiting,
                                summary: "请求权限或操作审批"
                            )
                            didChange = true
                        } else {
                            self.isWaitingForApproval = false
                            _ = try? LiveStatusStorage.write(
                                id: "codex-desktop",
                                tool: "Codex",
                                state: .running,
                                summary: "正在处理任务"
                            )
                            didChange = true
                        }
                    }
                }
            }

            if didChange {
                DispatchQueue.main.async {
                    onUpdate()
                }
            }
        }
    }
}

struct LiveToolGroup: Identifiable, Equatable {
    var id: String { tool }
    var tool: String
    var records: [LiveStatusRecord]
}

@MainActor
final class LiveStatusMonitor: ObservableObject {
    @Published private(set) var records: [LiveStatusRecord] = []
    @Published private(set) var isSimulating: Bool = false

    private var directoryFD: Int32 = -1
    private var dispatchSource: DispatchSourceFileSystemObject?
    private var pollTimer: Timer?
    private let codexDesktopWatcher = CodexDesktopLogWatcher()

    private let demoRecords: [LiveStatusRecord] = [
        LiveStatusRecord(
            id: "demo-1",
            tool: "Codex",
            state: .running,
            summary: "重构锁屏毛玻璃渲染管线",
            startedAt: Date().addingTimeInterval(-142),
            updatedAt: Date()
        ),
        LiveStatusRecord(
            id: "demo-2",
            tool: "Claude Code",
            state: .waiting,
            summary: "等待审批 · 执行单元测试",
            startedAt: Date().addingTimeInterval(-58),
            updatedAt: Date().addingTimeInterval(-5)
        ),
        LiveStatusRecord(
            id: "demo-3",
            tool: "Antigravity",
            state: .done,
            summary: "生成 macOS DMG 打包脚本",
            startedAt: Date().addingTimeInterval(-320),
            updatedAt: Date().addingTimeInterval(-25)
        )
    ]

    var displayedRecords: [LiveStatusRecord] {
        isSimulating ? demoRecords : records
    }

    var groupedRecords: [LiveToolGroup] {
        let grouped = Dictionary(grouping: displayedRecords, by: { $0.tool })
        return grouped.map { LiveToolGroup(tool: $0.key, records: $0.value) }
            .sorted { lhs, rhs in
                let lp = lhs.records.first?.state.sortPriority ?? 99
                let rp = rhs.records.first?.state.sortPriority ?? 99
                if lp != rp { return lp < rp }
                return lhs.tool < rhs.tool
            }
    }

    func start() {
        try? LiveStatusStorage.ensureDirectoryExists()
        reload()
        startWatcher()
        pollTimer?.invalidate()
        codexDesktopWatcher.poll { [weak self] in
            Task { @MainActor in self?.reload() }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.reload()
                self?.codexDesktopWatcher.poll { [weak self] in
                    Task { @MainActor in self?.reload() }
                }
            }
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        dispatchSource?.cancel()
        dispatchSource = nil
        if directoryFD >= 0 {
            close(directoryFD)
            directoryFD = -1
        }
    }

    func reload() {
        records = LiveStatusStorage.loadAll()
    }

    func startSimulation() {
        isSimulating = true
    }

    func clearSimulation() {
        isSimulating = false
    }

    func clearAllRealRecords() {
        try? LiveStatusStorage.clear(id: nil)
        reload()
    }

    private func startWatcher() {
        dispatchSource?.cancel()
        dispatchSource = nil
        if directoryFD >= 0 {
            close(directoryFD)
            directoryFD = -1
        }

        let path = LiveStatusStorage.liveStatusDirectory.path
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        directoryFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.reload()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        dispatchSource = source
    }
}

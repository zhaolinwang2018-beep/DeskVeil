import Foundation
import DeskVeilShared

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
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.reload()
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

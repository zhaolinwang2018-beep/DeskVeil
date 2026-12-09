import Foundation
import AppKit
import CoreGraphics

enum WindowFilterMode: String, CaseIterable, Identifiable, Codable {
    case off = "off"
    case blacklist = "blacklist"
    case whitelist = "whitelist"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "关闭"
        case .blacklist: return "黑名单模式"
        case .whitelist: return "白名单模式"
        }
    }

    var descriptionText: String {
        switch self {
        case .off:
            return "不针对单个应用窗口做额外遮挡，按锁屏主题统一展示。"
        case .blacklist:
            return "默认允许透出其他软件；黑名单中的软件（如微信）一旦出现在屏幕上，其窗口区域会被立即遮盖。"
        case .whitelist:
            return "仅允许透出白名单中指定软件的窗口，其余屏幕区域全部遮盖（即使其他软件在前台也不会泄露）。"
        }
    }
}

enum BlacklistAction: String, CaseIterable, Identifiable, Codable {
    case hideApps = "hideApps"
    case maskWindows = "maskWindows"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hideApps: return "自动隐藏软件"
        case .maskWindows: return "仅遮盖可见区域"
        }
    }

    var descriptionText: String {
        switch self {
        case .hideApps:
            return "锁屏时自动隐藏黑名单中的软件（解锁后自动恢复），不遮挡前台的正常窗口。"
        case .maskWindows:
            return "不隐藏软件，仅按窗口前后层级精确遮黑黑名单软件露出的区域，不会盖住盖在它前面的正常窗口。"
        }
    }
}

enum WindowMaskStyle: String, CaseIterable, Identifiable, Codable {
    case solidBlack = "solidBlack"
    case heavyDarkBlur = "heavyDarkBlur"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .solidBlack: return "纯黑遮盖"
        case .heavyDarkBlur: return "深黑磨砂"
        }
    }
}

struct AppFilterEntry: Codable, Identifiable, Equatable, Hashable {
    var id: String { bundleIdentifier.isEmpty ? name.lowercased() : bundleIdentifier.lowercased() }
    var name: String
    var bundleIdentifier: String

    func matches(bundleID: String?, ownerName: String) -> Bool {
        if !bundleIdentifier.isEmpty, let bundleID, !bundleID.isEmpty {
            if bundleID.caseInsensitiveCompare(bundleIdentifier) == .orderedSame {
                return true
            }
        }
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return false }
        let owner = ownerName.lowercased()
        if owner == target || owner.contains(target) {
            return true
        }
        // Common Chinese/English alias for WeChat
        if (target == "微信" || target == "wechat") && (owner.contains("wechat") || owner.contains("微信")) {
            return true
        }
        return false
    }

    static let commonPrivacyPresets: [AppFilterEntry] = [
        AppFilterEntry(name: "微信 (WeChat)", bundleIdentifier: "com.tencent.xinWeChat"),
        AppFilterEntry(name: "企业微信", bundleIdentifier: "com.tencent.WeWorkMac"),
        AppFilterEntry(name: "飞书 (Lark)", bundleIdentifier: "com.electron.lark"),
        AppFilterEntry(name: "钉钉 (DingTalk)", bundleIdentifier: "com.alibaba.DingTalkMac"),
        AppFilterEntry(name: "QQ", bundleIdentifier: "com.tencent.qq"),
        AppFilterEntry(name: "Telegram", bundleIdentifier: "ru.keepcoder.Telegram"),
        AppFilterEntry(name: "Slack", bundleIdentifier: "com.tinyspeck.slackmacgap"),
        AppFilterEntry(name: "邮件 (Mail)", bundleIdentifier: "com.apple.mail"),
        AppFilterEntry(name: "信息 (Messages)", bundleIdentifier: "com.apple.MobileSMS")
    ]
}

struct RunningAppInfo: Identifiable, Equatable {
    var id: String { bundleIdentifier.isEmpty ? name : bundleIdentifier }
    var name: String
    var bundleIdentifier: String
}

/// Ordered from frontmost to backmost (matching CGWindowListCopyWindowInfo Z-order).
struct TrackedWindowSnapshot: Equatable {
    var ownerName: String
    var bundleIdentifier: String?
    /// Global CoreGraphics top-left coordinates.
    var cgBounds: CGRect
    var isMatchedByList: Bool
}

@MainActor
final class WindowPrivacyMonitor: ObservableObject {
    @Published private(set) var windows: [TrackedWindowSnapshot] = []
    private var timer: Timer?
    private var hiddenAppPIDs: Set<pid_t> = []

    func start(
        mode: @escaping () -> WindowFilterMode,
        blacklistAction: @escaping () -> BlacklistAction,
        list: @escaping () -> [AppFilterEntry]
    ) {
        stop(restoreHidden: false)
        tick(mode: mode(), blacklistAction: blacklistAction(), list: list())
        timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick(mode: mode(), blacklistAction: blacklistAction(), list: list())
            }
        }
    }

    func stop(restoreHidden: Bool = true) {
        timer?.invalidate()
        timer = nil
        windows = []
        if restoreHidden {
            restoreHiddenApps()
        }
    }

    private func tick(mode: WindowFilterMode, blacklistAction: BlacklistAction, list: [AppFilterEntry]) {
        if mode == .blacklist && blacklistAction == .hideApps {
            hideMatchedBlacklistedApps(list: list)
            if !windows.isEmpty { windows = [] }
            return
        }
        refresh(mode: mode, list: list)
    }

    private func hideMatchedBlacklistedApps(list: [AppFilterEntry]) {
        guard !list.isEmpty else { return }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  app.processIdentifier != selfPID,
                  !app.isHidden else { continue }
            let ownerName = app.localizedName ?? ""
            let bundleID = app.bundleIdentifier
            if list.contains(where: { $0.matches(bundleID: bundleID, ownerName: ownerName) }) {
                if app.hide() {
                    hiddenAppPIDs.insert(app.processIdentifier)
                }
            }
        }
    }

    func restoreHiddenApps() {
        guard !hiddenAppPIDs.isEmpty else { return }
        let pids = hiddenAppPIDs
        hiddenAppPIDs.removeAll()
        for pid in pids {
            if let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated {
                app.unhide()
            }
        }
    }

    func refresh(mode: WindowFilterMode, list: [AppFilterEntry]) {
        guard mode != .off else {
            if !windows.isEmpty { windows = [] }
            return
        }

        let selfPID = ProcessInfo.processInfo.processIdentifier
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return
        }

        var pidToBundleID: [pid_t: String] = [:]
        var snapshots: [TrackedWindowSnapshot] = []

        for info in rawList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != selfPID else { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: boundsDict),
                  rect.width >= 20, rect.height >= 20 else {
                continue
            }

            let ownerName = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if ownerName == "Window Server" || ownerName == "Dock" || ownerName == "Control Center" || ownerName == "DeskVeil" {
                continue
            }

            let bundleID: String?
            if let cached = pidToBundleID[pid] {
                bundleID = cached.isEmpty ? nil : cached
            } else {
                let resolved = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
                pidToBundleID[pid] = resolved
                bundleID = resolved.isEmpty ? nil : resolved
            }

            let matched = list.contains { $0.matches(bundleID: bundleID, ownerName: ownerName) }
            snapshots.append(TrackedWindowSnapshot(
                ownerName: ownerName,
                bundleIdentifier: bundleID,
                cgBounds: rect,
                isMatchedByList: matched
            ))
        }

        if snapshots != windows {
            windows = snapshots
        }
    }

    /// Converts an NSScreen frame (Cocoa bottom-left) into CoreGraphics global top-left coordinates.
    static func cgFrame(for screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        return CGRect(
            x: screen.frame.origin.x,
            y: primaryHeight - screen.frame.origin.y - screen.frame.height,
            width: screen.frame.width,
            height: screen.frame.height
        )
    }

    /// Converts a window's global CG rect into local SwiftUI coordinates (origin top-left) for `screenCGFrame`.
    static func localRect(of windowCGFrame: CGRect, in screenCGFrame: CGRect) -> CGRect? {
        let inter = windowCGFrame.intersection(screenCGFrame)
        guard !inter.isNull, inter.width >= 2, inter.height >= 2 else { return nil }
        return CGRect(
            x: inter.origin.x - screenCGFrame.origin.x,
            y: inter.origin.y - screenCGFrame.origin.y,
            width: inter.width,
            height: inter.height
        )
    }

    static func listRunningUserApps() -> [RunningAppInfo] {
        let selfBundle = Bundle.main.bundleIdentifier ?? "local.deskveil.app"
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular && app.bundleIdentifier != selfBundle
        }
        var seen = Set<String>()
        var result: [RunningAppInfo] = []
        for app in apps {
            let name = app.localizedName ?? app.bundleIdentifier ?? ""
            let bid = app.bundleIdentifier ?? ""
            guard !name.isEmpty else { continue }
            let key = bid.isEmpty ? name.lowercased() : bid.lowercased()
            if seen.insert(key).inserted {
                result.append(RunningAppInfo(name: name, bundleIdentifier: bid))
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

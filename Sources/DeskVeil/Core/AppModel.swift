import Foundation
import AppKit
import SwiftUI
import DeskVeilShared

enum LockTheme: String, CaseIterable, Identifiable, Codable {
    case frosted = "frosted"
    case transparent = "transparent"
    case aurora = "aurora"
    case obsidian = "obsidian"
    case amberDusk = "amberDusk"
    case celadon = "celadon"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .frosted: return "磨砂玻璃"
        case .transparent: return "透明监看"
        case .aurora: return "极光靛蓝"
        case .obsidian: return "曜石深空"
        case .amberDusk: return "琥珀暮光"
        case .celadon: return "青瓷微澜"
        }
    }

    var subtitle: String {
        switch self {
        case .frosted: return "柔和虚化桌面，兼顾隐私与进度"
        case .transparent: return "自定义透明度，随时直看屏幕任务"
        case .aurora: return "深邃靛青渐变壁纸，完全遮蔽桌面"
        case .obsidian: return "极简深灰暗调，夜间专注护眼"
        case .amberDusk: return "温暖暮光色调，层次分明"
        case .celadon: return "清透青绿微光，舒缓视觉"
        }
    }

    var isWallpaper: Bool {
        switch self {
        case .frosted, .transparent: return false
        default: return true
        }
    }
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case dashboard
    case appearance
    case privacyShield
    case liveStatus
    case password
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "锁屏控制台"
        case .appearance: return "锁屏外观"
        case .privacyShield: return "应用隐私遮罩"
        case .liveStatus: return "AI 实时进度"
        case .password: return "密码与解锁"
        case .general: return "通用设置"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "lock.shield"
        case .appearance: return "sparkles.rectangle.stack"
        case .privacyShield: return "eye.slash.fill"
        case .liveStatus: return "cpu"
        case .password: return "key.fill"
        case .general: return "gearshape"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    // Navigation & Sheets
    @Published var selectedSection: SidebarSection = .dashboard
    @Published var showFirstLockPasswordSheet: Bool = false
    @Published var showHelpSheet: Bool = false
    @Published var bannerNotice: String?

    // Lock State
    @Published private(set) var isLocked: Bool = false
    @Published private(set) var isPreviewingLock: Bool = false
    @Published private(set) var hasPassword: Bool = false
    @Published private(set) var failedAttempts: Int = 0
    @Published private(set) var cooldownSecondsRemaining: Int = 0

    // Appearance Settings
    @Published var theme: LockTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    @Published var frostedIntensity: Double {
        didSet { defaults.set(frostedIntensity, forKey: Keys.frostedIntensity) }
    }
    @Published var transparencyLevel: Double {
        didSet { defaults.set(transparencyLevel, forKey: Keys.transparencyLevel) }
    }
    @Published var minimalLockMode: Bool {
        didSet { defaults.set(minimalLockMode, forKey: Keys.minimalLockMode) }
    }
    @Published var showLiveStatusOnLock: Bool {
        didSet { defaults.set(showLiveStatusOnLock, forKey: Keys.showLiveStatusOnLock) }
    }
    @Published var hideTaskTitlesPrivacyMode: Bool {
        didSet { defaults.set(hideTaskTitlesPrivacyMode, forKey: Keys.hideTaskTitles) }
    }
    @Published var enableLockAnimations: Bool {
        didSet { defaults.set(enableLockAnimations, forKey: Keys.enableLockAnimations) }
    }

    // Wake Settings
    @Published var keepSystemAwake: Bool {
        didSet { defaults.set(keepSystemAwake, forKey: Keys.keepSystemAwake) }
    }
    @Published var keepDisplayAwake: Bool {
        didSet { defaults.set(keepDisplayAwake, forKey: Keys.keepDisplayAwake) }
    }

    // Touch ID
    @Published var touchIDEnabled: Bool {
        didSet { defaults.set(touchIDEnabled, forKey: Keys.touchIDEnabled) }
    }
    @Published private(set) var touchIDAvailability: TouchIDAvailability = .available

    // General / Shortcut / Dock / Login Item
    @Published var shortcutBinding: ShortcutBinding {
        didSet { saveShortcut() }
    }
    @Published var shortcutEnabled: Bool {
        didSet {
            defaults.set(shortcutEnabled, forKey: Keys.shortcutEnabled)
            applyGlobalShortcut()
        }
    }
    @Published private(set) var shortcutError: String?

    @Published var alwaysShowDockIcon: Bool {
        didSet {
            defaults.set(alwaysShowDockIcon, forKey: Keys.alwaysShowDockIcon)
            onDockPreferenceChanged?(alwaysShowDockIcon)
        }
    }
    @Published private(set) var loginItemStatus: LoginItemStatus = .disabled

    // Window Privacy Shield (Blacklist / Whitelist)
    @Published var windowFilterMode: WindowFilterMode {
        didSet { defaults.set(windowFilterMode.rawValue, forKey: Keys.windowFilterMode) }
    }
    @Published var blacklistAction: BlacklistAction {
        didSet { defaults.set(blacklistAction.rawValue, forKey: Keys.blacklistAction) }
    }
    @Published var windowMaskStyle: WindowMaskStyle {
        didSet { defaults.set(windowMaskStyle.rawValue, forKey: Keys.windowMaskStyle) }
    }
    @Published var blacklistedApps: [AppFilterEntry] {
        didSet { saveAppList(blacklistedApps, forKey: Keys.blacklistedApps) }
    }
    @Published var whitelistedApps: [AppFilterEntry] {
        didSet { saveAppList(whitelistedApps, forKey: Keys.whitelistedApps) }
    }
    @Published private(set) var runningApps: [RunningAppInfo] = []

    // AI Live Status Master Switch & Tools
    @Published var liveStatusMasterEnabled: Bool {
        didSet { defaults.set(liveStatusMasterEnabled, forKey: Keys.liveStatusMasterEnabled) }
    }
    @Published var approvalPopupEnabled: Bool {
        didSet {
            defaults.set(approvalPopupEnabled, forKey: Keys.approvalPopupEnabled)
            approvalCoordinator.onLockStateChanged()
        }
    }
    @Published var completionPopupEnabled: Bool {
        didSet {
            defaults.set(completionPopupEnabled, forKey: Keys.completionPopupEnabled)
            approvalCoordinator.onLockStateChanged()
        }
    }
    @Published private(set) var toolStatuses: [ToolIntegrationStatus] = []

    // Subsystems
    let credentialStore = CredentialStore()
    let touchID = TouchIDAuthenticator()
    let wakeManager = WakeAssertionManager()
    let shortcutManager = GlobalShortcutManager()
    let loginItemManager = LoginItemManager()
    let liveMonitor = LiveStatusMonitor()
    let integrations = LiveStatusIntegrations()
    let lockCoordinator = LockCoordinator()
    let windowPrivacyMonitor = WindowPrivacyMonitor()
    let approvalCoordinator = ApprovalPopupCoordinator()

    var onDockPreferenceChanged: ((Bool) -> Void)?
    var onLockStateChanged: ((Bool) -> Void)?

    private let defaults = UserDefaults.standard
    private var cooldownTimer: Timer?

    private enum Keys {
        static let theme = "deskveil.theme"
        static let frostedIntensity = "deskveil.frostedIntensity"
        static let transparencyLevel = "deskveil.transparencyLevel"
        static let minimalLockMode = "deskveil.minimalLockMode"
        static let showLiveStatusOnLock = "deskveil.showLiveStatusOnLock"
        static let hideTaskTitles = "deskveil.hideTaskTitles"
        static let enableLockAnimations = "deskveil.enableLockAnimations"
        static let keepSystemAwake = "deskveil.keepSystemAwake"
        static let keepDisplayAwake = "deskveil.keepDisplayAwake"
        static let touchIDEnabled = "deskveil.touchIDEnabled"
        static let shortcutBinding = "deskveil.shortcutBinding"
        static let shortcutEnabled = "deskveil.shortcutEnabled"
        static let alwaysShowDockIcon = "deskveil.alwaysShowDockIcon"
        static let liveStatusMasterEnabled = "deskveil.liveStatusMasterEnabled"
        static let approvalPopupEnabled = "deskveil.approvalPopupEnabled"
        static let completionPopupEnabled = "deskveil.completionPopupEnabled"
        static let windowFilterMode = "deskveil.windowFilterMode"
        static let blacklistAction = "deskveil.blacklistAction"
        static let windowMaskStyle = "deskveil.windowMaskStyle"
        static let blacklistedApps = "deskveil.blacklistedApps"
        static let whitelistedApps = "deskveil.whitelistedApps"
    }

    init() {
        let savedTheme = defaults.string(forKey: Keys.theme).flatMap(LockTheme.init(rawValue:)) ?? .frosted
        self.theme = savedTheme
        self.frostedIntensity = defaults.object(forKey: Keys.frostedIntensity) as? Double ?? 70
        self.transparencyLevel = defaults.object(forKey: Keys.transparencyLevel) as? Double ?? 35
        self.minimalLockMode = defaults.bool(forKey: Keys.minimalLockMode)
        self.showLiveStatusOnLock = defaults.object(forKey: Keys.showLiveStatusOnLock) as? Bool ?? true
        self.hideTaskTitlesPrivacyMode = defaults.bool(forKey: Keys.hideTaskTitles)
        self.enableLockAnimations = defaults.object(forKey: Keys.enableLockAnimations) as? Bool ?? true
        self.keepSystemAwake = defaults.object(forKey: Keys.keepSystemAwake) as? Bool ?? true
        self.keepDisplayAwake = defaults.object(forKey: Keys.keepDisplayAwake) as? Bool ?? false
        self.touchIDEnabled = defaults.object(forKey: Keys.touchIDEnabled) as? Bool ?? true
        self.shortcutEnabled = defaults.object(forKey: Keys.shortcutEnabled) as? Bool ?? true
        self.alwaysShowDockIcon = defaults.bool(forKey: Keys.alwaysShowDockIcon)
        self.liveStatusMasterEnabled = defaults.bool(forKey: Keys.liveStatusMasterEnabled)
        self.approvalPopupEnabled = defaults.object(forKey: Keys.approvalPopupEnabled) as? Bool ?? true
        self.completionPopupEnabled = defaults.object(forKey: Keys.completionPopupEnabled) as? Bool ?? true
        self.windowFilterMode = defaults.string(forKey: Keys.windowFilterMode).flatMap(WindowFilterMode.init(rawValue:)) ?? .off
        self.blacklistAction = defaults.string(forKey: Keys.blacklistAction).flatMap(BlacklistAction.init(rawValue:)) ?? .hideApps
        self.windowMaskStyle = defaults.string(forKey: Keys.windowMaskStyle).flatMap(WindowMaskStyle.init(rawValue:)) ?? .solidBlack
        if let data = defaults.data(forKey: Keys.blacklistedApps),
           let decoded = try? JSONDecoder().decode([AppFilterEntry].self, from: data) {
            self.blacklistedApps = decoded
        } else {
            self.blacklistedApps = [
                AppFilterEntry(name: "微信 (WeChat)", bundleIdentifier: "com.tencent.xinWeChat")
            ]
        }
        if let data = defaults.data(forKey: Keys.whitelistedApps),
           let decoded = try? JSONDecoder().decode([AppFilterEntry].self, from: data) {
            self.whitelistedApps = decoded
        } else {
            self.whitelistedApps = []
        }

        if let data = defaults.data(forKey: Keys.shortcutBinding),
           let decoded = try? JSONDecoder().decode(ShortcutBinding.self, from: data) {
            self.shortcutBinding = decoded
        } else {
            self.shortcutBinding = .default
        }

        if liveStatusMasterEnabled {
            integrations.connectAllDetected()
        } else {
            integrations.repairOutdatedPathsIfNeeded()
        }
        refreshEnvironmentState()
        liveMonitor.start()
        approvalCoordinator.start(model: self)
        applyGlobalShortcut()
    }

    func refreshEnvironmentState() {
        hasPassword = credentialStore.hasPassword
        touchIDAvailability = touchID.checkAvailability()
        loginItemStatus = loginItemManager.currentStatus()
        toolStatuses = integrations.scanAll()
        refreshRunningApps()
    }

    func refreshRunningApps() {
        runningApps = WindowPrivacyMonitor.listRunningUserApps()
    }

    var activeFilterList: [AppFilterEntry] {
        switch windowFilterMode {
        case .blacklist: return blacklistedApps
        case .whitelist: return whitelistedApps
        case .off: return []
        }
    }

    func toggleApp(_ entry: AppFilterEntry, inBlacklist: Bool) {
        if inBlacklist {
            if let idx = blacklistedApps.firstIndex(where: { $0.id == entry.id }) {
                blacklistedApps.remove(at: idx)
            } else {
                blacklistedApps.append(entry)
            }
        } else {
            if let idx = whitelistedApps.firstIndex(where: { $0.id == entry.id }) {
                whitelistedApps.remove(at: idx)
            } else {
                whitelistedApps.append(entry)
            }
        }
    }

    func isApp(_ entry: AppFilterEntry, inBlacklist: Bool) -> Bool {
        let target = inBlacklist ? blacklistedApps : whitelistedApps
        return target.contains(where: { $0.id == entry.id })
    }

    func removeApp(_ entry: AppFilterEntry, fromBlacklist: Bool) {
        if fromBlacklist {
            blacklistedApps.removeAll { $0.id == entry.id }
        } else {
            whitelistedApps.removeAll { $0.id == entry.id }
        }
    }

    private func saveAppList(_ list: [AppFilterEntry], forKey key: String) {
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: key)
        }
    }

    private func startWindowPrivacyMonitorIfNeeded() {
        windowPrivacyMonitor.start(
            mode: { [weak self] in self?.windowFilterMode ?? .off },
            blacklistAction: { [weak self] in self?.blacklistAction ?? .hideApps },
            list: { [weak self] in self?.activeFilterList ?? [] }
        )
    }

    // MARK: - Lock / Unlock / Preview

    func requestLock() {
        guard !isLocked else { return }
        if !credentialStore.hasPassword {
            showFirstLockPasswordSheet = true
            return
        }
        if isPreviewingLock {
            endLockPreview()
        }
        isLocked = true
        let wakeResult = wakeManager.activate(
            keepSystemAwake: keepSystemAwake,
            keepDisplayAwake: keepDisplayAwake
        )
        if !wakeResult.systemOK {
            bannerNotice = "未能启用后台防休眠断言，将跟随系统睡眠设置。"
        } else if !wakeResult.displayOK {
            bannerNotice = "未能启用屏幕常亮断言，显示器将跟随系统熄屏设置。"
        }
        startWindowPrivacyMonitorIfNeeded()
        approvalCoordinator.onLockStateChanged()
        lockCoordinator.presentLock(model: self, preview: false)
        onLockStateChanged?(true)
    }

    func startLockPreview() {
        guard !isLocked else { return }
        isPreviewingLock = true
        startWindowPrivacyMonitorIfNeeded()
        lockCoordinator.presentLock(model: self, preview: true)
    }

    func endLockPreview() {
        guard isPreviewingLock else { return }
        isPreviewingLock = false
        windowPrivacyMonitor.stop()
        lockCoordinator.dismiss()
    }

    func attemptUnlock(password: String) -> String? {
        guard cooldownSecondsRemaining == 0 else {
            return "请在 \(cooldownSecondsRemaining) 秒后重试。"
        }
        do {
            if try credentialStore.verify(password: password) {
                completeUnlock()
                return nil
            } else {
                failedAttempts += 1
                if failedAttempts >= 5 {
                    startCooldown(seconds: min(30, (failedAttempts - 4) * 5))
                }
                return "密码不正确，请重试。"
            }
        } catch {
            return error.localizedDescription
        }
    }

    func attemptTouchIDUnlock() async -> String? {
        guard touchIDEnabled else { return "未开启 Touch ID 解锁。" }
        let availability = touchID.checkAvailability()
        touchIDAvailability = availability
        guard availability.isUsable else {
            return availability.descriptionText
        }
        let result = await touchID.authenticateWithBiometrics()
        switch result {
        case .success:
            completeUnlock()
            return nil
        case .failure(let error):
            return error.localizedDescription
        }
    }

    func unlockFromEmbeddedTouchID() {
        guard isLocked else { return }
        completeUnlock()
    }

    private func completeUnlock() {
        failedAttempts = 0
        cooldownTimer?.invalidate()
        cooldownTimer = nil
        cooldownSecondsRemaining = 0
        isLocked = false
        wakeManager.releaseAll()
        windowPrivacyMonitor.stop()
        lockCoordinator.dismiss()
        approvalCoordinator.onLockStateChanged()
        onLockStateChanged?(false)
    }

    private func startCooldown(seconds: Int) {
        cooldownTimer?.invalidate()
        cooldownSecondsRemaining = seconds
        cooldownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self else { timer.invalidate(); return }
                if self.cooldownSecondsRemaining > 1 {
                    self.cooldownSecondsRemaining -= 1
                } else {
                    self.cooldownSecondsRemaining = 0
                    timer.invalidate()
                }
            }
        }
    }

    // MARK: - Password Management

    func setInitialPassword(_ password: String, andLock: Bool) throws {
        try credentialStore.setPassword(password)
        hasPassword = true
        showFirstLockPasswordSheet = false
        bannerNotice = "应用密码已设置。"
        if andLock {
            requestLock()
        }
    }

    func changePassword(current: String, newPassword: String) throws {
        try credentialStore.changePassword(current: current, newPassword: newPassword)
        hasPassword = true
        bannerNotice = "应用密码已更新。"
    }

    func resetPasswordAfterSystemAuth(newPassword: String) async throws {
        let authResult = await touchID.authenticateDeviceOwnerForReset()
        switch authResult {
        case .success:
            try credentialStore.setPassword(newPassword)
            hasPassword = true
            bannerNotice = "已通过系统验证并重置应用密码。"
        case .failure(let error):
            throw error
        }
    }

    // MARK: - Global Shortcut

    func updateShortcut(_ binding: ShortcutBinding) {
        shortcutBinding = binding
        applyGlobalShortcut()
    }

    func resetShortcutToDefault() {
        shortcutBinding = .default
        applyGlobalShortcut()
    }

    private func saveShortcut() {
        if let data = try? JSONEncoder().encode(shortcutBinding) {
            defaults.set(data, forKey: Keys.shortcutBinding)
        }
    }

    func applyGlobalShortcut() {
        shortcutError = nil
        guard shortcutEnabled else {
            shortcutManager.unregister()
            return
        }
        let status = shortcutManager.register(binding: shortcutBinding) { [weak self] in
            Task { @MainActor in
                self?.requestLock()
            }
        }
        if status != noErr {
            shortcutError = "全局快捷键注册失败（错误码 \(status)），可能已被其他应用占用。"
        }
    }

    // MARK: - Login Item

    func toggleLoginItem(_ enabled: Bool) {
        do {
            try loginItemManager.setEnabled(enabled)
            loginItemStatus = loginItemManager.currentStatus()
        } catch {
            bannerNotice = "无法更改登录项：\(error.localizedDescription)"
            loginItemStatus = loginItemManager.currentStatus()
        }
    }

    // MARK: - AI Integrations

    func setLiveStatusMaster(_ enabled: Bool) {
        liveStatusMasterEnabled = enabled
        if enabled {
            integrations.connectAllDetected()
            bannerNotice = "已自动接入本机检测到的 AI 编程工具。"
        } else {
            integrations.disconnectAll()
            liveMonitor.clearAllRealRecords()
            bannerNotice = "已关闭 AI 实时进度并清理写入的本地配置。"
        }
        rescanTools()
    }

    func toggleToolIntegration(_ tool: LiveToolID, connect: Bool) {
        do {
            if connect {
                try integrations.connect(tool: tool)
                bannerNotice = "已接入 \(tool.displayName)。"
            } else {
                try integrations.disconnect(tool: tool)
                bannerNotice = "已断开 \(tool.displayName)。"
            }
        } catch {
            bannerNotice = "更新 \(tool.displayName) 配置失败：\(error.localizedDescription)"
        }
        rescanTools()
    }

    func rescanTools() {
        toolStatuses = integrations.scanAll()
    }

    var connectedToolsCount: Int {
        toolStatuses.filter { $0.state == .connected }.count
    }

    var detectedToolsCount: Int {
        toolStatuses.filter { $0.state != .notInstalled }.count
    }
}

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var model: AppModel!
    private var statusItem: NSStatusItem!
    private var consoleWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel()
        model.onDockPreferenceChanged = { [weak self] alwaysShow in
            self?.updateActivationPolicy(alwaysShowDock: alwaysShow)
        }
        model.onLockStateChanged = { [weak self] locked in
            self?.updateMenuBarIcon(locked: locked)
        }

        setupMainMenu()
        setupStatusItem()
        updateActivationPolicy(alwaysShowDock: model.alwaysShowDockIcon)
        openConsoleWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openConsoleWindow()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model?.isLocked == true {
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.wakeManager.releaseAll()
        model.shortcutManager.unregister()
        model.liveMonitor.stop()
        model.approvalCoordinator.stop()
        model.windowPrivacyMonitor.stop(restoreHidden: true)
        model.lockCoordinator.dismiss()
    }

    func windowWillClose(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == consoleWindow {
            updateActivationPolicy(alwaysShowDock: model.alwaysShowDockIcon)
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateMenuBarIcon(locked: false)

        let menu = NSMenu()
        let lockItem = NSMenuItem(title: "立即锁屏", action: #selector(lockNowAction), keyEquivalent: "l")
        lockItem.target = self
        menu.addItem(lockItem)

        menu.addItem(.separator())

        let consoleItem = NSMenuItem(title: "打开控制台", action: #selector(openConsoleAction), keyEquivalent: ",")
        consoleItem.target = self
        menu.addItem(consoleItem)

        let settingsItem = NSMenuItem(title: "通用设置…", action: #selector(openSettingsAction), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出静幕", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func updateMenuBarIcon(locked: Bool) {
        guard let button = statusItem.button else { return }
        let symbol = locked ? "lock.shield.fill" : "lock.shield"
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "DeskVeil")
        button.toolTip = locked ? "静幕 · 桌面已锁定" : "静幕 · 点击锁定桌面"
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出静幕", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func updateActivationPolicy(alwaysShowDock: Bool) {
        let hasVisibleConsole = consoleWindow?.isVisible == true
        let policy: NSApplication.ActivationPolicy = (alwaysShowDock || hasVisibleConsole) ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
    }

    private func openConsoleWindow() {
        if let consoleWindow {
            NSApp.setActivationPolicy(.regular)
            consoleWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "DeskVeil · 静幕"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.contentView = NSHostingView(rootView: MainConsoleView(model: model))

        consoleWindow = window
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func lockNowAction() {
        model.requestLock()
    }

    @objc private func openConsoleAction() {
        model.selectedSection = .dashboard
        openConsoleWindow()
    }

    @objc private func openSettingsAction() {
        model.selectedSection = .general
        openConsoleWindow()
    }

    @objc private func quitAction() {
        guard !model.isLocked else { return }
        NSApp.terminate(nil)
    }
}

@main
struct DeskVeilMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

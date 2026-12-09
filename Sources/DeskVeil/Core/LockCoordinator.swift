import Foundation
import AppKit
import SwiftUI

final class LockPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        // Ignore Escape while truly locked; preview mode handles its own exit button.
    }
}

@MainActor
final class LockCoordinator {
    private var panels: [LockPanel] = []
    private var screenObserver: NSObjectProtocol?
    private var keyMonitor: Any?
    private var isPreviewMode: Bool = false
    private weak var model: AppModel?

    func presentLock(model: AppModel, preview: Bool) {
        self.model = model
        self.isPreviewMode = preview
        teardownPanels()

        if !preview {
            let options: NSApplication.PresentationOptions = [
                .hideDock,
                .hideMenuBar,
                .disableProcessSwitching,
                .disableForceQuit,
                .disableHideApplication,
                .disableSessionTermination
            ]
            NSApp.presentationOptions = options
            installLockKeyGuard()
        }

        buildPanels(model: model, preview: preview)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let model = self.model else { return }
                self.teardownPanels()
                self.buildPanels(model: model, preview: self.isPreviewMode)
            }
        }
    }

    func dismiss() {
        removeLockKeyGuard()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        teardownPanels()
        NSApp.presentationOptions = []
    }

    private func installLockKeyGuard() {
        removeLockKeyGuard()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.isPreviewMode, self.model?.isLocked == true else {
                return event
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
            // Swallow Cmd+Q (quit), Cmd+W (close), Cmd+H (hide), Cmd+M (minimize), Cmd+, (settings), Cmd+Tab
            if flags.contains(.command) {
                if ["q", "w", "h", "m", ","].contains(chars) || event.keyCode == 48 {
                    return nil
                }
            }
            return event
        }
    }

    private func removeLockKeyGuard() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func buildPanels(model: AppModel, preview: Bool) {
        let screens = NSScreen.screens
        let primaryScreen = NSScreen.main ?? screens.first

        var primaryPanel: LockPanel?

        for screen in screens {
            let panel = LockPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.setFrame(screen.frame, display: true)
            panel.level = preview ? .floating : .screenSaver
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = false
            panel.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle
            ]

            let isPrimary = (screen == primaryScreen)
            let screenCGFrame = WindowPrivacyMonitor.cgFrame(for: screen)
            let rootView = LockFaceView(
                model: model,
                isPreview: preview,
                isPrimaryDisplay: isPrimary,
                screenCGFrame: screenCGFrame
            )
            panel.contentView = NSHostingView(rootView: rootView)
            panel.orderFrontRegardless()
            panels.append(panel)
            if isPrimary {
                primaryPanel = panel
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        (primaryPanel ?? panels.first)?.makeKeyAndOrderFront(nil)
    }

    private func teardownPanels() {
        for panel in panels {
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
    }
}

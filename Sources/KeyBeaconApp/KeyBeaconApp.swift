import AppKit
import SwiftUI
import KeyBeaconCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = AppController()
    private var statusItem: NSStatusItem!
    private var panelController: MenuBarPanelController!
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.toolTip = "KeyBeacon"
        }

        let contentView = MenuBarPopoverView(
            controller: controller,
            onOpenSettings: { [weak self] in
                self?.openSettingsWindow()
            },
            onQuit: {
                NSApp.terminate(nil)
            },
            onHeightChange: { [weak self] height in
                self?.panelController.updateHeight(height)
            }
        )
        panelController = MenuBarPanelController(rootView: contentView)

        controller.onMenuBarUpdate = { [weak self] in
            self?.updateStatusIcon()
        }
        controller.onOpenSettings = { [weak self] in
            self?.openSettingsWindow()
        }

        updateStatusIcon()
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        panelController?.close()
        controller.stop()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        panelController.toggle(relativeTo: button)
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let palette = controller.activePalette
        let image = MenuBarIconRenderer.makeStatusImage(
            isActive: controller.effectiveIsActive,
            highlightEnabled: controller.settings.highlightMenuBar,
            accentColor: palette.primaryNS
        )
        button.image = image
        button.imagePosition = .imageOnly
        button.toolTip = controller.effectiveIsActive
            ? controller.l10n.statusTooltipActive
            : controller.l10n.statusTooltipStandby
        settingsWindow?.title = controller.l10n.settingsWindowTitle
    }

    private func openSettingsWindow() {
        panelController?.close()

        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(controller: controller))
            let window = NSWindow(contentViewController: hosting)
            window.title = controller.l10n.settingsWindowTitle
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.center()
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("KeyBeaconSettingsWindow")
            self.settingsWindow = window
        }

        if let settingsWindow {
            settingsWindow.title = controller.l10n.settingsWindowTitle
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
        }
    }
}

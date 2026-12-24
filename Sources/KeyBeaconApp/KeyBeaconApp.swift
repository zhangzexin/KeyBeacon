import AppKit
import SwiftUI
import KeyBeaconCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = AppController()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.toolTip = "KeyBeacon"
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                controller: controller,
                onOpenSettings: { [weak self] in
                    self?.openSettingsWindow()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )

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
        controller.stop()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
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
    }

    private func openSettingsWindow() {
        popover.performClose(nil)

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

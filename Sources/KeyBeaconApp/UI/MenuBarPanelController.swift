import AppKit
import SwiftUI

final class MenuBarPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .transient,
            .ignoresCycle
        ]
    }
}

@MainActor
final class MenuBarPanelController {
    let panelWidth: CGFloat = 320

    private let panel: MenuBarPanel
    private let hostingView: NSHostingView<AnyView>
    private weak var anchorButton: NSStatusBarButton?
    private var anchorTopY: CGFloat = 0
    private var anchorMidX: CGFloat = 0
    private var anchorScreen: NSScreen?
    private var lastHeight: CGFloat = 0

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?

    var isShown: Bool {
        panel.isVisible
    }

    init<Content: View>(rootView: Content) {
        self.panel = MenuBarPanel(frame: NSRect(x: 0, y: 0, width: panelWidth, height: 320))
        self.hostingView = NSHostingView(rootView: AnyView(rootView))
        self.hostingView.translatesAutoresizingMaskIntoConstraints = true
        self.hostingView.autoresizingMask = [.width, .height]
        self.panel.contentView = self.hostingView
        self.panel.onEscape = { [weak self] in
            self?.close()
        }
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if isShown {
            close()
        } else {
            show(relativeTo: button)
        }
    }

    func show(relativeTo button: NSStatusBarButton) {
        anchorButton = button

        let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        anchorScreen = screen

        let buttonScreenRect: NSRect
        if let btnWin = button.window {
            let inWin = button.convert(button.bounds, to: nil)
            buttonScreenRect = btnWin.convertToScreen(inWin)
        } else if let screen {
            buttonScreenRect = NSRect(x: screen.visibleFrame.maxX - 80, y: screen.visibleFrame.maxY, width: 32, height: 22)
        } else {
            buttonScreenRect = NSRect(x: 800, y: 900, width: 32, height: 22)
        }

        if let screen {
            anchorTopY = min(screen.visibleFrame.maxY, buttonScreenRect.minY) - 6
        } else {
            anchorTopY = buttonScreenRect.minY - 6
        }
        anchorMidX = buttonScreenRect.midX

        hostingView.layoutSubtreeIfNeeded()
        let measured = hostingView.fittingSize.height
        applyFrame(height: measured)

        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        installEventMonitors()
    }

    func updateHeight(_ newHeight: CGFloat) {
        guard newHeight > 80 else { return }
        if abs(newHeight - lastHeight) < 1.0 && panel.isVisible {
            return
        }
        applyFrame(height: newHeight, animated: panel.isVisible)
    }

    func close() {
        removeEventMonitors()
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func applyFrame(height rawHeight: CGFloat, animated: Bool = false) {
        guard let screen = anchorScreen ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let maxHeight = max(200, visible.height - 16)
        let clampedHeight = min(max(rawHeight, 120), maxHeight)
        lastHeight = clampedHeight

        let desiredX = anchorMidX - panelWidth * 0.5
        let clampedX = min(max(desiredX, visible.minX + 8), visible.maxX - panelWidth - 8)
        let desiredY = anchorTopY - clampedHeight
        let clampedY = max(visible.minY + 8, desiredY)

        let targetFrame = NSRect(x: round(clampedX), y: round(clampedY), width: panelWidth, height: round(clampedHeight))

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrame(targetFrame, display: true)
            hostingView.frame = NSRect(origin: .zero, size: targetFrame.size)
        }
    }

    private func installEventMonitors() {
        removeEventMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isShown else { return }
                self.close()
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.isShown else { return event }
            if event.window == self.panel {
                return event
            }
            if let btnWin = self.anchorButton?.window, event.window == btnWin {
                return event
            }
            self.close()
            return event
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isShown else { return event }
            if event.keyCode == 53 { // Escape
                self.close()
                return nil
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

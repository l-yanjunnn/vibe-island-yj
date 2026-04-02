import AppKit
import SwiftUI

// MARK: - Custom NSPanel that CAN become key window
// This is the critical fix: standard NSPanel with .nonactivatingPanel returns false
// for canBecomeKey, which prevents SwiftUI buttons from receiving action events.

class ClickablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }  // don't steal main from other apps
}

// MARK: - Notch Window Controller

class NotchWindowController {
    private var panel: ClickablePanel!
    let vm: NotchViewModel

    init(viewModel: NotchViewModel) {
        self.vm = viewModel
        setupPanel()
    }

    private func setupPanel() {
        guard let screen = NSScreen.main else { return }

        let contentView = NotchContentView(vm: vm)
        let hostingView = TrackingHostingView(rootView: contentView, controller: self)

        let panelWidth: CGFloat = vm.expandedWidth + 40
        let panelHeight: CGFloat = 520
        let x = screen.frame.midX - panelWidth / 2
        let y = screen.frame.maxY - panelHeight

        panel = ClickablePanel(
            contentRect: NSRect(x: x, y: y, width: panelWidth, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .popUpMenu  // above menus but below screen saver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.contentView = hostingView
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func handleMouseEntered() {
        vm.mouseEntered()
        // Now this actually works because canBecomeKey returns true
        panel.makeKey()
    }

    func handleMouseExited() {
        vm.mouseExited()
    }
}

// MARK: - Tracking hosting view

class TrackingHostingView<Content: View>: NSHostingView<Content> {
    weak var controller: NotchWindowController?

    init(rootView: Content, controller: NotchWindowController) {
        self.controller = controller
        super.init(rootView: rootView)
        setupTracking()
    }

    @MainActor required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    @available(*, unavailable)
    required init(rootView: Content) {
        fatalError("Use init(rootView:controller:)")
    }

    private func setupTracking() {
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) {
        controller?.handleMouseEntered()
    }

    override func mouseExited(with event: NSEvent) {
        controller?.handleMouseExited()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true  // click-through: first click activates AND performs action
    }

    override var acceptsFirstResponder: Bool {
        return true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        super.mouseDown(with: event)
    }
}

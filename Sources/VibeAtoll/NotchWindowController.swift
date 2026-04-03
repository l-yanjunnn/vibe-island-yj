import AppKit
import SwiftUI
import Combine

class ClickablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { makeKey() }
        super.sendEvent(event)
    }
}

class NotchWindowController {
    private var panel: ClickablePanel!
    let vm: NotchViewModel
    private var mouseMonitor: Any?
    private var localMonitor: Any?
    private var isMouseInContent = false
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: NotchViewModel) {
        self.vm = viewModel
        setupPanel()
        setupMouseTracking()
        observeContentSize()
    }

    deinit {
        if let m = mouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
    }

    private func setupPanel() {
        guard let screen = NSScreen.main else { return }
        let notch = vm.notch

        // Start with collapsed size — panel is EXACTLY the content size
        let w = vm.collapsedWidth
        let h = vm.collapsedHeight
        let x = notch.centerX - w / 2
        let y = screen.frame.maxY - h  // top edge flush with screen top

        panel = ClickablePanel(
            contentRect: NSRect(x: x, y: y, width: w, height: h),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false

        let controller = NSHostingController(rootView:
            NotchContentView(vm: vm)
                .ignoresSafeArea()
        )
        controller.view.wantsLayer = true
        controller.view.layer?.backgroundColor = .clear

        panel.contentViewController = controller
    }

    func show() {
        panel.orderFrontRegardless()
    }

    // MARK: - Resize panel to match content (kills gray border)

    private func observeContentSize() {
        // Watch for expand/collapse and resize the panel to match
        vm.$isExpanded
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.resizePanelToContent()
            }
            .store(in: &cancellables)

        // Also watch session count changes (affects expanded height)
        vm.sessionStore.$sessions
            .receive(on: RunLoop.main)
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.resizePanelToContent()
            }
            .store(in: &cancellables)
    }

    private func resizePanelToContent() {
        guard let screen = NSScreen.main else { return }
        let notch = vm.notch

        let w = vm.currentWidth
        let h = vm.currentHeight
        let x = notch.centerX - w / 2
        let y = screen.frame.maxY - h  // anchor to screen top

        let newFrame = NSRect(x: x, y: y, width: w, height: h)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(newFrame, display: true)
        }
    }

    // MARK: - Mouse tracking

    private func setupMouseTracking() {
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.checkMousePosition()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.checkMousePosition()
            return event
        }
        Timer.publish(every: 0.3, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.checkMousePosition() }
            .store(in: &cancellables)
    }

    private func checkMousePosition() {
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        // Pad the panel frame slightly for easier targeting
        let padded = frame.insetBy(dx: -6, dy: -6)
        let inside = padded.contains(mouse)

        if inside && !isMouseInContent {
            isMouseInContent = true
            DispatchQueue.main.async {
                self.vm.mouseEntered()
                self.panel.makeKey()
            }
        } else if !inside && isMouseInContent {
            isMouseInContent = false
            DispatchQueue.main.async {
                self.vm.mouseExited()
            }
        }
    }
}

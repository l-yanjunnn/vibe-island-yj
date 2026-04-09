import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private var sessionStore: SessionStore!
    private var viewModel: NotchViewModel!
    private var socketServer: SocketServer?
    private var approvalManager: ApprovalManager!
    private var soundManager: SoundManager!
    private var hotKeyManager: HotKeyManager?
    private var settingsController: SettingsWindowController?
    private var onboardingController: OnboardingWindowController?
    private var accessibilityTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Request accessibility permission (needed for global hotkeys)
        requestAccessibilityPermission()

        // Initialize components
        approvalManager = ApprovalManager()
        soundManager = SoundManager()
        sessionStore = SessionStore()
        sessionStore.approvalManager = approvalManager
        sessionStore.soundManager = soundManager

        viewModel = NotchViewModel(sessionStore: sessionStore)
        viewModel.approvalManager = approvalManager
        viewModel.soundManager = soundManager

        settingsController = SettingsWindowController()
        onboardingController = OnboardingWindowController()

        // Approval resolved callback → update session + auto-collapse
        approvalManager.onApprovalResolved = { [weak self] requestId, sessionId, behavior in
            guard let self else { return }
            // Update session status back to running
            if let idx = self.sessionStore.sessions.firstIndex(where: { $0.id == sessionId }) {
                self.sessionStore.sessions[idx].status = .running
                self.sessionStore.sessions[idx].pendingApprovalId = nil
                self.sessionStore.sessions[idx].lastMessage = behavior == "allow" ? "Approved ✓" : "Denied ✗"
            }
            // Auto-collapse after approval (1.5s delay)
            self.viewModel.autoCollapse(delay: 1.5)
        }

        // Socket server — receives hook events
        socketServer = SocketServer { [weak self] event in
            guard let self else { return }
            self.sessionStore.handleEvent(event)

            // Auto-expand behaviors based on event type
            switch event.hookEventName {
            case "PermissionRequest":
                // Needs attention — expand and stay open
                self.viewModel.autoExpand(reason: "PermissionRequest")

            case "Stop", "SessionEnd":
                // Session finished — brief pulse
                self.viewModel.pulseExpand()

            case "PreCompact":
                // Context compacting — brief notification
                self.viewModel.pulseExpand()

            default:
                break
            }
        }
        socketServer?.start()

        // Install hooks
        HookInstaller.install()

        // Scan for already-running Claude Code sessions
        sessionStore.scanExistingSessions()

        // Global hotkey ⌘⇧N
        hotKeyManager = HotKeyManager { [weak self] in
            guard let self else { return }
            if self.viewModel.isExpanded {
                self.viewModel.mouseExited()
            } else {
                self.viewModel.mouseEntered()
            }
        }

        // Status bar
        setupStatusItem()

        // Periodic cleanup
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.approvalManager.cleanup()
            self?.cleanupEndedSessions()
        }

        // Show onboarding or notch
        onboardingController?.showIfNeeded { [weak self] in
            self?.showNotch()
        }

        if onboardingController?.needsOnboarding == false {
            showNotch()
        }
    }

    private func showNotch() {
        guard notchController == nil else { return }
        notchController = NotchWindowController(viewModel: viewModel)
        notchController?.show()
        print("[VibeAtoll] v0.5.1 Ready")
    }

    func applicationWillTerminate(_ notification: Notification) {
        socketServer?.stop()
    }

    // MARK: - Auto-cleanup ended sessions (after 5 minutes)

    private func cleanupEndedSessions() {
        let cutoff = Date().addingTimeInterval(-300)
        sessionStore.sessions.removeAll { session in
            (session.status == .done || session.status == .idle)
            && session.startedAt < cutoff
        }
    }

    // MARK: - Status bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem?.button {
            button.image = NSImage(
                systemSymbolName: "sparkles",
                accessibilityDescription: "Vibe Atoll"
            )
        }

        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        menu.addItem(withTitle: "Vibe Atoll v0.5.1", action: nil, keyEquivalent: "")
        menu.items.first?.isEnabled = false
        menu.addItem(.separator())

        let toggleItem = NSMenuItem(title: "Toggle Panel  ⌘⇧N", action: #selector(togglePanel), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())

        let soundLabel = soundManager.isEnabled ? "Sound: On ✓" : "Sound: Off"
        let soundItem = NSMenuItem(title: soundLabel, action: #selector(toggleSound), keyEquivalent: "")
        soundItem.target = self
        menu.addItem(soundItem)
        menu.addItem(.separator())

        let count = sessionStore.sessions.count
        let pending = approvalManager.pendingApprovals.count
        var sessionLabel = "Sessions: \(count)"
        if pending > 0 { sessionLabel += " (\(pending) pending)" }
        let sessionItem = NSMenuItem(title: sessionLabel, action: nil, keyEquivalent: "")
        sessionItem.isEnabled = false
        menu.addItem(sessionItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    @objc private func togglePanel() {
        if viewModel.isExpanded {
            viewModel.mouseExited()
        } else {
            viewModel.mouseEntered()
        }
    }

    @objc private func toggleSound() {
        soundManager.isEnabled.toggle()
        rebuildMenu()
    }

    @objc private func openSettings() {
        settingsController?.show(soundManager: soundManager, sessionStore: sessionStore)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Permissions

    private func requestAccessibilityPermission() {
        let trusted = AXIsProcessTrustedWithOptions(
            [kAXTrustedCheckOptionPrompt.takeRetainedValue(): true] as CFDictionary
        )
        if trusted {
            print("[Permissions] Accessibility: granted")
        } else {
            print("[Permissions] Accessibility: requesting — system dialog should appear")
            startAccessibilityPolling()
        }
    }

    /// Poll for accessibility permission grant, then auto-restart the app
    private func startAccessibilityPolling() {
        accessibilityTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            if AXIsProcessTrusted() {
                timer.invalidate()
                self?.accessibilityTimer = nil
                print("[Permissions] Accessibility granted — restarting app to apply")
                Self.restartApp()
            }
        }
    }

    /// Restart the app by launching a new instance and terminating this one
    private static func restartApp() {
        let url = Bundle.main.bundleURL
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = [url.path]
        try? task.run()
        // Brief delay to let the new instance start launching
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSApp.terminate(nil)
        }
    }
}

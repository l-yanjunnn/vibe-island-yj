import SwiftUI
import ServiceManagement

// MARK: - Settings Window Controller

class SettingsWindowController {
    private var window: NSWindow?

    func show(soundManager: SoundManager, sessionStore: SessionStore) {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = SettingsView(soundManager: soundManager, sessionStore: sessionStore)
        let hostingController = NSHostingController(rootView: view)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "Vibe Island YJ — Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 480, height: 560))
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @ObservedObject var soundManager: SoundManager
    @ObservedObject var sessionStore: SessionStore
    @State private var launchAtLogin = false
    @State private var autoHideWhenIdle = true
    @State private var selectedDisplay = "Automatic"
    @State private var layoutMode = "Clean"
    @State private var hookStatuses: [String: HookStatus] = [:]

    var body: some View {
        TabView {
            generalTab.tabItem { Label("General", systemImage: "gear") }
            soundTab.tabItem { Label("Sound", systemImage: "speaker.wave.2") }
            hooksTab.tabItem { Label("Hooks", systemImage: "link") }
            aboutTab.tabItem { Label("About", systemImage: "info.circle") }
        }
        .padding(20)
        .onAppear { checkStatuses() }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }
            }

            Section("Display") {
                Picker("Screen", selection: $selectedDisplay) {
                    Text("Automatic").tag("Automatic")
                    Text("Built-in Display").tag("Built-in")
                    Text("Main Display").tag("Main")
                }

                Picker("Layout", selection: $layoutMode) {
                    Text("Clean — More space for menu bar").tag("Clean")
                    Text("Detailed — Session titles at a glance").tag("Detailed")
                }
            }

            Section("Behavior") {
                Toggle("Auto-hide when no active sessions", isOn: $autoHideWhenIdle)
            }

            Section("Sessions") {
                HStack {
                    Text("Active sessions: \(sessionStore.sessions.count)")
                    Spacer()
                    Button("Clear Ended") {
                        sessionStore.sessions.removeAll {
                            $0.status == .done || $0.status == .idle
                        }
                    }
                    .disabled(sessionStore.sessions.allSatisfy {
                        $0.status != .done && $0.status != .idle
                    })
                }
            }
        }
    }

    // MARK: - Sound Tab

    private var soundTab: some View {
        Form {
            Section("Sound Effects") {
                Toggle("Enable Sound Effects", isOn: $soundManager.isEnabled)

                HStack {
                    Text("Volume")
                    Slider(value: $soundManager.volume, in: 0...1, step: 0.1)
                    Text("\(Int(soundManager.volume * 100))%")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                .disabled(!soundManager.isEnabled)
            }

            Section("Sound Map") {
                SoundPreviewRow(label: "Session Start", desc: "New session begins", sound: "Blow", soundManager: soundManager)
                SoundPreviewRow(label: "Task Acknowledge", desc: "Prompt submitted", sound: "Pop", soundManager: soundManager)
                SoundPreviewRow(label: "Tool Complete", desc: "Tool finished", sound: "Tink", soundManager: soundManager)
                SoundPreviewRow(label: "Approval Needed", desc: "Permission pending", sound: "Sosumi", soundManager: soundManager)
                SoundPreviewRow(label: "Context Limit", desc: "Context compacting", sound: "Purr", soundManager: soundManager)
                SoundPreviewRow(label: "Session Stop", desc: "Agent stopped", sound: "Glass", soundManager: soundManager)
                SoundPreviewRow(label: "Error", desc: "Tool failure", sound: "Basso", soundManager: soundManager)
            }
        }
    }

    // MARK: - Hooks Tab

    private var hooksTab: some View {
        Form {
            Section("CLI Hooks") {
                Text("Hooks are configured automatically when the app launches.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(HookInstaller.hookEvents, id: \.self) { event in
                    HStack {
                        Image(systemName: hookStatuses[event] == .installed ? "checkmark.circle.fill" : "xmark.circle")
                            .foregroundStyle(hookStatuses[event] == .installed ? .green : .red)
                        Text(event)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Text(hookStatuses[event]?.label ?? "Unknown")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                HStack {
                    Button("Reinstall Hooks") {
                        HookInstaller.install()
                        checkStatuses()
                    }
                    Button("Uninstall Hooks") {
                        HookInstaller.uninstall()
                        checkStatuses()
                    }
                    .foregroundStyle(.red)
                }
            }

            Section("IDE Extensions") {
                HStack {
                    Image(systemName: "desktopcomputer")
                    Text("VS Code / Cursor")
                    Spacer()
                    Text("Phase 4+ (coming soon)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundStyle(.blue)

            Text("Vibe Island YJ")
                .font(.title.bold())
            Text("v0.4.0")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("A Dynamic Island for your AI coding tools")
                .font(.body)
                .foregroundStyle(.secondary)

            Divider().padding(.horizontal, 60)

            VStack(spacing: 4) {
                Text("Built from scratch with SwiftUI + AppKit")
                Text("Socket: \(SocketServer.socketPath)")
                Text("Hooks: \(HookInstaller.hookScriptPath)")
            }
            .font(.caption)
            .foregroundStyle(.tertiary)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Helpers

    private func checkStatuses() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: HookInstaller.settingsPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: HookInstaller.settingsPath)),
              let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hooks = settings["hooks"] as? [String: Any] else {
            for event in HookInstaller.hookEvents {
                hookStatuses[event] = .notInstalled
            }
            return
        }

        for event in HookInstaller.hookEvents {
            if let entries = hooks[event] as? [[String: Any]] {
                let found = entries.contains { entry in
                    (entry["hooks"] as? [[String: Any]])?.contains {
                        ($0["command"] as? String)?.contains("vibe-island-yj") == true
                    } ?? false
                }
                hookStatuses[event] = found ? .installed : .notInstalled
            } else {
                hookStatuses[event] = .notInstalled
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("[Settings] Launch at login error: \(error)")
            }
        }
    }
}

// MARK: - Sound Preview Row

struct SoundPreviewRow: View {
    let label: String
    let desc: String
    let sound: String
    var soundManager: SoundManager

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 13, weight: .medium))
                Text(desc).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(sound)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
            Button("▶") {
                let path = "/System/Library/Sounds/\(sound).aiff"
                let url = URL(fileURLWithPath: path)
                if let player = try? AVAudioPlayer(contentsOf: url) {
                    player.volume = soundManager.volume
                    player.play()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}

import AVFoundation

// MARK: - Hook Status

enum HookStatus {
    case installed
    case notInstalled

    var label: String {
        switch self {
        case .installed:    return "Active"
        case .notInstalled: return "Not installed"
        }
    }
}

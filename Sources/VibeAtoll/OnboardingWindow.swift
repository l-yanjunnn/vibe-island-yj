import SwiftUI
import AppKit

// MARK: - Onboarding Window Controller

class OnboardingWindowController {
    private var window: NSWindow?
    private static let hasOnboardedKey = "com.yj.vibe-atoll.hasOnboarded"

    var needsOnboarding: Bool {
        !UserDefaults.standard.bool(forKey: Self.hasOnboardedKey)
    }

    func showIfNeeded(completion: @escaping () -> Void) {
        guard needsOnboarding else {
            completion()
            return
        }
        show(completion: completion)
    }

    func show(completion: @escaping () -> Void) {
        let view = OnboardingView {
            UserDefaults.standard.set(true, forKey: Self.hasOnboardedKey)
            self.window?.close()
            completion()
        }

        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hostingController)
        window.title = ""
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask = [.titled, .fullSizeContentView]
        window.setContentSize(NSSize(width: 520, height: 480))
        window.center()
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        window.makeKeyAndOrderFront(nil)

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    let onComplete: () -> Void
    @State private var currentPage = 0
    @State private var detectedTerminals: [DetectedApp] = []
    @State private var detectedAgents: [DetectedApp] = []

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                // Page content
                TabView(selection: $currentPage) {
                    welcomePage.tag(0)
                    featuresPage.tag(1)
                    environmentPage.tag(2)
                    readyPage.tag(3)
                }
                .tabViewStyle(.automatic)

                // Navigation
                HStack {
                    // Page dots
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle()
                                .fill(i == currentPage ? Color.white : Color.white.opacity(0.3))
                                .frame(width: 6, height: 6)
                        }
                    }

                    Spacer()

                    if currentPage < 3 {
                        Button("Next") {
                            withAnimation { currentPage += 1 }
                        }
                        .buttonStyle(OnboardingButtonStyle())
                    } else {
                        Button("Start Vibing") {
                            onComplete()
                        }
                        .buttonStyle(OnboardingButtonStyle(isPrimary: true))
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 30)
            }
        }
        .onAppear { detectEnvironment() }
    }

    // MARK: - Pages

    private var welcomePage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            Text("Vibe Atoll")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("A Dynamic Island for your\nAI coding tools")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var featuresPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Everything. One glance.")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 16) {
                FeatureRow(icon: "eye.fill", color: .green,
                           title: "Permissions at a glance",
                           desc: "See and approve tool requests from the notch")
                FeatureRow(icon: "arrow.up.right", color: .blue,
                           title: "Click to jump",
                           desc: "Jump to the exact terminal tab in one click")
                FeatureRow(icon: "speaker.wave.2.fill", color: .purple,
                           title: "Audio feedback",
                           desc: "Hear your agents work — 7 distinct sound events")
                FeatureRow(icon: "keyboard.fill", color: .orange,
                           title: "⌘⇧N hotkey",
                           desc: "Toggle the panel from anywhere")
            }
            .padding(.horizontal, 40)
            Spacer()
        }
    }

    private var environmentPage: some View {
        VStack(spacing: 0) {
            Text("Your Environment")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.top, 32)
                .padding(.bottom, 20)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("AI Agents")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))

                    ForEach(detectedAgents) { app in
                        DetectedAppRow(app: app)
                    }

                    Text("Terminals & IDEs")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.top, 8)

                    ForEach(detectedTerminals) { app in
                        DetectedAppRow(app: app)
                    }
                }
                .padding(.horizontal, 40)
            }

            Text("Hooks are configured automatically. No action needed.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.4))
                .padding(.vertical, 12)
        }
    }

    private var readyPage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("All set!")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("The atoll awaits.\nStart coding to light it up.")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Environment detection

    private func detectEnvironment() {
        let agents: [(String, String)] = [
            ("Claude Code", "com.anthropic.claude-code"),
            ("Cursor", "com.todesktop.230313mzl4w4u92"),
        ]
        let terminals: [(String, String)] = [
            ("iTerm2", "com.googlecode.iterm2"),
            ("Terminal", "com.apple.Terminal"),
            ("VS Code", "com.microsoft.VSCode"),
            ("Ghostty", "com.mitchellh.ghostty"),
            ("Warp", "dev.warp.Warp-Stable"),
            ("Kitty", "net.kovidgoyal.kitty"),
        ]

        detectedAgents = agents.map { name, bid in
            let found = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) != nil
            return DetectedApp(name: name, bundleId: bid, isDetected: found)
        }
        // Claude Code CLI — check if `claude` command exists
        if detectedAgents.first(where: { $0.name == "Claude Code" })?.isDetected == false {
            let fm = FileManager.default
            let paths = ["/usr/local/bin/claude", "/opt/homebrew/bin/claude",
                         NSHomeDirectory() + "/.npm/bin/claude"]
            if paths.contains(where: { fm.fileExists(atPath: $0) }) {
                if let idx = detectedAgents.firstIndex(where: { $0.name == "Claude Code" }) {
                    detectedAgents[idx].isDetected = true
                }
            }
        }

        detectedTerminals = terminals.map { name, bid in
            let found = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) != nil
            return DetectedApp(name: name, bundleId: bid, isDetected: found)
        }
    }
}

// MARK: - Supporting views

struct FeatureRow: View {
    let icon: String
    let color: Color
    let title: String
    let desc: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

struct DetectedApp: Identifiable {
    let id = UUID()
    let name: String
    let bundleId: String
    var isDetected: Bool
}

struct DetectedAppRow: View {
    let app: DetectedApp

    var body: some View {
        HStack {
            Circle()
                .fill(app.isDetected ? .green : .gray.opacity(0.3))
                .frame(width: 8, height: 8)
            Text(app.name)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
            Text(app.isDetected ? "detected" : "not found")
                .font(.system(size: 11))
                .foregroundStyle(app.isDetected ? .green.opacity(0.7) : .white.opacity(0.3))
        }
        .padding(.vertical, 3)
    }
}

struct OnboardingButtonStyle: ButtonStyle {
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(
                Capsule().fill(isPrimary ? .blue : .white.opacity(0.15))
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
    }
}

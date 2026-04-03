import AVFoundation
import AppKit

/// Plays sound effects for different hook events
class SoundManager: ObservableObject {
    @Published var isEnabled = true
    @Published var volume: Float = 0.6

    private var players: [String: AVAudioPlayer] = [:]

    /// Map event types to macOS system sounds
    private let soundMap: [String: String] = [
        "SessionStart":     "/System/Library/Sounds/Blow.aiff",
        "UserPromptSubmit": "/System/Library/Sounds/Pop.aiff",
        "PostToolUse":      "/System/Library/Sounds/Tink.aiff",
        "Stop":             "/System/Library/Sounds/Glass.aiff",
        "PermissionRequest": "/System/Library/Sounds/Sosumi.aiff",
        "Error":            "/System/Library/Sounds/Basso.aiff",
        "PreCompact":       "/System/Library/Sounds/Purr.aiff",
    ]

    func play(for eventName: String) {
        guard isEnabled else { return }

        let key = mapEventToSound(eventName)
        guard let path = soundMap[key] else { return }

        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self else { return }
            do {
                let url = URL(fileURLWithPath: path)
                let player = try AVAudioPlayer(contentsOf: url)
                player.volume = self.volume
                player.prepareToPlay()
                player.play()

                // Keep reference so player isn't deallocated
                DispatchQueue.main.async {
                    self.players[key] = player
                }
            } catch {
                print("[SoundManager] Failed to play \(key): \(error)")
            }
        }
    }

    private func mapEventToSound(_ eventName: String) -> String {
        switch eventName {
        case "SessionStart", "SessionEnd":
            return "SessionStart"
        case "UserPromptSubmit":
            return "UserPromptSubmit"
        case "PreToolUse", "PostToolUse":
            return "PostToolUse"
        case "PermissionRequest", "Notification":
            return "PermissionRequest"
        case "Stop":
            return "Stop"
        case "PreCompact":
            return "PreCompact"
        default:
            return "PostToolUse"
        }
    }

    /// Play error sound
    func playError() {
        guard isEnabled, let path = soundMap["Error"] else { return }
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self else { return }
            if let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)) {
                player.volume = self.volume
                player.play()
                DispatchQueue.main.async { self.players["Error"] = player }
            }
        }
    }
}

import Foundation

/// Manages permission approval decisions.
/// Flow: hook script sends PermissionRequest → polls decision file → app writes decision → hook reads it
class ApprovalManager: ObservableObject {
    static let decisionsDir = "/tmp/vibe-island-yj-decisions"

    @Published var pendingApprovals: [PendingApproval] = []

    /// Callback when an approval is resolved — used to update session status and auto-collapse
    var onApprovalResolved: ((String, String, String) -> Void)?  // (requestId, sessionId, behavior)

    init() {
        try? FileManager.default.createDirectory(
            atPath: Self.decisionsDir,
            withIntermediateDirectories: true
        )
    }

    // MARK: - Register a pending approval

    func addApproval(sessionId: String, toolName: String, toolInput: [String: Any]?, requestId: String) {
        // Avoid duplicates
        guard !pendingApprovals.contains(where: { $0.id == requestId }) else { return }

        let approval = PendingApproval(
            id: requestId,
            sessionId: sessionId,
            toolName: toolName,
            toolInput: toolInput,
            receivedAt: Date()
        )
        pendingApprovals.append(approval)
        print("[ApprovalManager] Added approval: \(requestId) for session \(sessionId), tool: \(toolName)")
    }

    /// Find pending approval for a session
    func pendingApproval(for sessionId: String) -> PendingApproval? {
        pendingApprovals.first { $0.sessionId == sessionId }
    }

    // MARK: - Resolve approval

    func allow(requestId: String) {
        resolve(requestId: requestId, behavior: "allow")
    }

    func deny(requestId: String) {
        resolve(requestId: requestId, behavior: "deny")
    }

    func allowAll(requestId: String) {
        resolve(requestId: requestId, behavior: "allow")
    }

    private func resolve(requestId: String, behavior: String) {
        guard let approval = pendingApprovals.first(where: { $0.id == requestId }) else {
            print("[ApprovalManager] No pending approval for \(requestId)")
            return
        }

        let sessionId = approval.sessionId

        // Write decision file for the hook script to pick up
        writeDecision(requestId: requestId, behavior: behavior)
        print("[ApprovalManager] Resolved \(requestId) → \(behavior)")

        // Remove from pending list
        pendingApprovals.removeAll { $0.id == requestId }

        // Notify callback
        onApprovalResolved?(requestId, sessionId, behavior)
    }

    private func writeDecision(requestId: String, behavior: String) {
        let decision: [String: Any] = [
            "hookSpecificOutput": [
                "decision": [
                    "behavior": behavior
                ]
            ]
        ]

        let path = "\(Self.decisionsDir)/\(requestId).json"
        if let data = try? JSONSerialization.data(withJSONObject: decision, options: []) {
            do {
                try data.write(to: URL(fileURLWithPath: path))
                print("[ApprovalManager] Wrote decision file: \(path)")
            } catch {
                print("[ApprovalManager] Failed to write decision: \(error)")
            }
        }
    }

    /// Clean up old decision files (older than 5 minutes)
    func cleanup() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: Self.decisionsDir) else { return }
        let cutoff = Date().addingTimeInterval(-300)

        for file in files where file.hasSuffix(".json") {
            let path = "\(Self.decisionsDir)/\(file)"
            if let attrs = try? fm.attributesOfItem(atPath: path),
               let modified = attrs[.modificationDate] as? Date,
               modified < cutoff {
                try? fm.removeItem(atPath: path)
            }
        }
    }
}

struct PendingApproval: Identifiable {
    let id: String
    let sessionId: String
    let toolName: String
    let toolInput: [String: Any]?
    let receivedAt: Date

    var description: String {
        switch toolName {
        case "Bash":
            if let input = toolInput, let cmd = input["command"] as? String {
                return "$ \(String(cmd.prefix(60)))"
            }
            return "Run shell command"
        case "Edit":
            if let input = toolInput, let path = input["file_path"] as? String {
                return "Edit \(URL(fileURLWithPath: path).lastPathComponent)"
            }
            return "Edit file"
        case "Write":
            if let input = toolInput, let path = input["file_path"] as? String {
                return "Create \(URL(fileURLWithPath: path).lastPathComponent)"
            }
            return "Create file"
        default:
            return "Use \(toolName)"
        }
    }
}

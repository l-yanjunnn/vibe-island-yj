import Foundation

enum SessionStatus: String {
    case running
    case waitingApproval
    case done
    case error
    case idle

    var label: String {
        switch self {
        case .running:          return "Running"
        case .waitingApproval:  return "Needs Approval"
        case .done:             return "Done"
        case .error:            return "Error"
        case .idle:             return "Idle"
        }
    }

    var icon: String {
        switch self {
        case .running:          return "circle.fill"
        case .waitingApproval:  return "exclamationmark.circle.fill"
        case .done:             return "checkmark.circle.fill"
        case .error:            return "xmark.circle.fill"
        case .idle:             return "moon.circle.fill"
        }
    }

    var color: String {
        switch self {
        case .running:          return "running"
        case .waitingApproval:  return "approval"
        case .done:             return "done"
        case .error:            return "error"
        case .idle:             return "idle"
        }
    }
}

struct Session: Identifiable {
    let id: String
    var name: String
    var projectPath: String
    var status: SessionStatus
    var lastMessage: String
    var startedAt: Date
    var toolName: String?
    var tasksDone: Int
    var tasksTotal: Int
    var pendingApprovalId: String?  // tool_use_id when waiting for approval
}

class SessionStore: ObservableObject {
    @Published var sessions: [Session] = []

    var approvalManager: ApprovalManager?
    var soundManager: SoundManager?

    /// Derive a short project name from cwd path
    private static func projectName(from cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "session" }
        return URL(fileURLWithPath: cwd).lastPathComponent
    }

    // MARK: - Handle hook events

    func handleEvent(_ event: HookEvent) {
        let sid = event.sessionId

        // Play sound for this event
        soundManager?.play(for: event.hookEventName)

        switch event.hookEventName {

        case "SessionStart":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .running
                sessions[idx].lastMessage = "Session started"
                sessions[idx].pendingApprovalId = nil
                if let cwd = event.cwd {
                    sessions[idx].projectPath = cwd
                    sessions[idx].name = Self.projectName(from: cwd)
                }
            } else {
                let session = Session(
                    id: sid,
                    name: Self.projectName(from: event.cwd),
                    projectPath: event.cwd ?? "",
                    status: .running,
                    lastMessage: "Session started",
                    startedAt: Date(),
                    toolName: nil,
                    tasksDone: 0,
                    tasksTotal: 0,
                    pendingApprovalId: nil
                )
                sessions.insert(session, at: 0)
            }

        case "SessionEnd":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .done
                sessions[idx].lastMessage = "Session ended"
                sessions[idx].toolName = nil
                sessions[idx].pendingApprovalId = nil
            }

        case "UserPromptSubmit":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .running
                let prompt = event.prompt ?? ""
                let preview = prompt.prefix(60)
                sessions[idx].lastMessage = "You: \(preview)"
                sessions[idx].toolName = nil
                sessions[idx].tasksTotal += 1
            }

        case "PreToolUse":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .running
                sessions[idx].toolName = event.toolName
                sessions[idx].lastMessage = describeToolUse(event)
            }

        case "PostToolUse":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .running
                sessions[idx].toolName = event.toolName
                sessions[idx].lastMessage = "Done: \(event.toolName ?? "tool")"
                sessions[idx].tasksDone += 1
                sessions[idx].pendingApprovalId = nil
            }

        case "PermissionRequest":
            // Must match hook.sh fallback: d.get('tool_use_id', d.get('session_id','unknown'))
            let requestId = event.toolUseId ?? sid
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .waitingApproval
                let tool = event.toolName ?? "action"
                sessions[idx].lastMessage = "Waiting approval: \(tool)"
                sessions[idx].toolName = event.toolName
                sessions[idx].pendingApprovalId = requestId
            }
            // Register in approval manager
            approvalManager?.addApproval(
                sessionId: sid,
                toolName: event.toolName ?? "unknown",
                toolInput: event.toolInput?.dictValue,
                requestId: requestId
            )

        case "Notification":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                if event.notificationType == "permission_prompt" {
                    sessions[idx].status = .waitingApproval
                }
                if let msg = event.message {
                    sessions[idx].lastMessage = String(msg.prefix(80))
                }
            }

        case "Stop":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].status = .idle
                sessions[idx].lastMessage = "Stopped"
                sessions[idx].toolName = nil
                sessions[idx].pendingApprovalId = nil
            }

        case "SubagentStart":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                let agentType = event.agentType ?? "agent"
                sessions[idx].lastMessage = "Spawned \(agentType) subagent"
            }

        case "SubagentStop":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].lastMessage = "Subagent finished"
            }

        case "PreCompact":
            if let idx = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[idx].lastMessage = "Compacting context..."
            }

        default:
            break
        }
    }

    // MARK: - Tool description

    private func describeToolUse(_ event: HookEvent) -> String {
        let tool = event.toolName ?? "tool"
        guard let input = event.toolInput?.dictValue else {
            return "Using \(tool)..."
        }

        switch tool {
        case "Read":
            if let path = input["file_path"] as? String {
                return "Reading \(URL(fileURLWithPath: path).lastPathComponent)"
            }
        case "Edit":
            if let path = input["file_path"] as? String {
                return "Editing \(URL(fileURLWithPath: path).lastPathComponent)"
            }
        case "Write":
            if let path = input["file_path"] as? String {
                return "Writing \(URL(fileURLWithPath: path).lastPathComponent)"
            }
        case "Bash":
            if let cmd = input["command"] as? String {
                return "$ \(String(cmd.prefix(50)))"
            }
        case "Glob":
            if let pattern = input["pattern"] as? String {
                return "Searching \(pattern)"
            }
        case "Grep":
            if let pattern = input["pattern"] as? String {
                return "Grep: \(pattern)"
            }
        case "Agent":
            if let desc = input["description"] as? String {
                return "Agent: \(desc)"
            }
        default:
            break
        }

        return "Using \(tool)..."
    }

    // MARK: - Scan existing Claude Code sessions

    /// Scan for already-running Claude Code processes and create initial session entries.
    /// This allows the app to pick up sessions that started before Vibe Atoll was launched.
    func scanExistingSessions() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let discovered = Self.discoverRunningSessions()
            guard !discovered.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                for session in discovered {
                    // Don't duplicate if already tracked
                    if !self.sessions.contains(where: { $0.id == session.id || $0.projectPath == session.projectPath }) {
                        self.sessions.append(session)
                    }
                }
                if !discovered.isEmpty {
                    print("[SessionStore] Discovered \(discovered.count) existing session(s)")
                }
            }
        }
    }

    /// Use `ps` to find running claude processes and extract their working directories
    private static func discoverRunningSessions() -> [Session] {
        // Find claude processes with their PIDs
        let pgrep = Process()
        let pgrepPipe = Pipe()
        pgrep.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        pgrep.arguments = ["-f", "claude"]
        pgrep.standardOutput = pgrepPipe
        pgrep.standardError = FileHandle.nullDevice
        try? pgrep.run()
        pgrep.waitUntilExit()

        let pidData = pgrepPipe.fileHandleForReading.readDataToEndOfFile()
        let pidText = String(data: pidData, encoding: .utf8) ?? ""
        let pids = pidText.components(separatedBy: "\n").compactMap { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

        guard !pids.isEmpty else { return [] }

        var sessions: [Session] = []
        var seenPaths = Set<String>()

        for pid in pids {
            // Get the working directory via lsof
            let lsof = Process()
            let lsofPipe = Pipe()
            lsof.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            lsof.arguments = ["-p", pid, "-Fn", "-d", "cwd"]
            lsof.standardOutput = lsofPipe
            lsof.standardError = FileHandle.nullDevice
            try? lsof.run()
            lsof.waitUntilExit()

            let lsofData = lsofPipe.fileHandleForReading.readDataToEndOfFile()
            let lsofText = String(data: lsofData, encoding: .utf8) ?? ""

            // lsof output format: lines starting with 'n' contain the path
            var cwd: String?
            for line in lsofText.components(separatedBy: "\n") {
                if line.hasPrefix("n") && !line.hasPrefix("n/dev") {
                    cwd = String(line.dropFirst())
                    break
                }
            }

            guard let path = cwd, !path.isEmpty, !seenPaths.contains(path) else { continue }
            seenPaths.insert(path)

            // Generate a stable session ID from the PID
            let sessionId = "discovered-\(pid)"
            let name = projectName(from: path)

            sessions.append(Session(
                id: sessionId,
                name: name,
                projectPath: path,
                status: .running,
                lastMessage: "Discovered (running before app launch)",
                startedAt: Date(),
                toolName: nil,
                tasksDone: 0,
                tasksTotal: 0,
                pendingApprovalId: nil
            ))
        }

        return sessions
    }

    // MARK: - Mock data (for testing)

    static func mockData() -> SessionStore {
        let store = SessionStore()
        store.sessions = [
            Session(
                id: "sess-001", name: "Claude_YJ",
                projectPath: "~/Nutstore Files/Claude_YJ",
                status: .running,
                lastMessage: "正在编辑 NotchContentView.swift...",
                startedAt: Date().addingTimeInterval(-1200),
                toolName: "Edit", tasksDone: 3, tasksTotal: 7
            ),
            Session(
                id: "sess-002", name: "Vault-InfoTech",
                projectPath: "~/Nutstore Files/Vault-InfoTech",
                status: .waitingApproval,
                lastMessage: "需要执行 npm install，等待审批",
                startedAt: Date().addingTimeInterval(-3600),
                toolName: "Bash", tasksDone: 1, tasksTotal: 4
            ),
        ]
        return store
    }
}

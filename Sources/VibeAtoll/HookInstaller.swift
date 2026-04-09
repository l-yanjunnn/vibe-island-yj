import Foundation

/// Installs and manages Claude Code hooks that send events to our socket
struct HookInstaller {
    static let hookScriptDir = NSHomeDirectory() + "/.vibe-atoll"
    static let hookScriptPath = hookScriptDir + "/hook.sh"
    static let settingsPath = NSHomeDirectory() + "/.claude/settings.json"

    /// All hook event types we want to listen to
    static let hookEvents = [
        "SessionStart", "SessionEnd", "UserPromptSubmit",
        "PreToolUse", "PostToolUse", "PermissionRequest",
        "Notification", "Stop", "SubagentStart", "SubagentStop", "PreCompact"
    ]

    /// Install the hook script and configure Claude Code settings
    static func install() {
        createHookScript()
        cleanupOldHooks()
        configureClaudeSettings()
    }

    /// Remove our hooks from Claude Code settings
    static func uninstall() {
        removeClaudeSettings()
        try? FileManager.default.removeItem(atPath: hookScriptDir)
    }

    // MARK: - Hook script

    private static func createHookScript() {
        try? FileManager.default.createDirectory(
            atPath: hookScriptDir,
            withIntermediateDirectories: true
        )

        // Phase 3: PermissionRequest is blocking — waits for decision file
        // All other events are fire-and-forget
        let script = """
        #!/bin/bash
        # Vibe Atoll — Claude Code Hook Script
        # Reads hook event from stdin, forwards to Unix socket.
        # For PermissionRequest: waits for a decision file and outputs it.

        SOCKET="/tmp/vibe-atoll.sock"
        DECISIONS_DIR="/tmp/vibe-atoll-decisions"

        # Read all stdin
        INPUT=$(cat)

        # Only forward if socket exists
        if [ -S "$SOCKET" ]; then
            echo "$INPUT" | /usr/bin/nc -U -w 1 "$SOCKET" 2>/dev/null || true
        fi

        # Extract event name
        EVENT=$(echo "$INPUT" | /usr/bin/python3 -c "import sys,json; print(json.load(sys.stdin).get('hook_event_name',''))" 2>/dev/null)

        if [ "$EVENT" = "PermissionRequest" ]; then
            # Extract tool_use_id as request ID
            REQ_ID=$(echo "$INPUT" | /usr/bin/python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_use_id', d.get('session_id','unknown')))" 2>/dev/null)
            DECISION_FILE="$DECISIONS_DIR/$REQ_ID.json"

            # Poll for decision file (max 300 seconds = 5 min)
            WAITED=0
            while [ $WAITED -lt 300 ]; do
                if [ -f "$DECISION_FILE" ]; then
                    cat "$DECISION_FILE"
                    rm -f "$DECISION_FILE"
                    exit 0
                fi
                sleep 0.5
                WAITED=$((WAITED + 1))
            done

            # Timeout: deny by default
            echo '{"hookSpecificOutput":{"decision":{"behavior":"deny"}}}'
            exit 0
        fi

        exit 0
        """

        try? script.write(toFile: hookScriptPath, atomically: true, encoding: .utf8)

        // Make executable
        let attrs: [FileAttributeKey: Any] = [.posixPermissions: 0o755]
        try? FileManager.default.setAttributes(attrs, ofItemAtPath: hookScriptPath)

        // Ensure decisions directory exists
        try? FileManager.default.createDirectory(
            atPath: "/tmp/vibe-atoll-decisions",
            withIntermediateDirectories: true
        )

        print("[HookInstaller] Created hook script at \(hookScriptPath)")
    }

    // MARK: - Clean up hooks from old app versions (vibe-island, vibe-island-yj)

    private static func cleanupOldHooks() {
        let fm = FileManager.default
        let settingsURL = URL(fileURLWithPath: settingsPath)

        guard fm.fileExists(atPath: settingsPath),
              let data = try? Data(contentsOf: settingsURL),
              var settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var hooks = settings["hooks"] as? [String: Any] else { return }

        let oldMarkers = ["vibe-island/", "vibe-island-yj/"]

        for event in hooks.keys {
            guard var eventHooks = hooks[event] as? [[String: Any]] else { continue }

            eventHooks.removeAll { entry in
                if let hookList = entry["hooks"] as? [[String: Any]] {
                    return hookList.contains { h in
                        guard let cmd = h["command"] as? String else { return false }
                        return oldMarkers.contains { cmd.contains($0) }
                    }
                }
                return false
            }

            if eventHooks.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = eventHooks
            }
        }

        settings["hooks"] = hooks

        if let data = try? JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys]
        ) {
            try? data.write(to: settingsURL)
            print("[HookInstaller] Cleaned up old hooks from previous app versions")
        }
    }

    // MARK: - Claude Code settings.json

    private static func configureClaudeSettings() {
        let fm = FileManager.default
        let settingsURL = URL(fileURLWithPath: settingsPath)

        // Read existing settings
        var settings: [String: Any] = [:]
        if fm.fileExists(atPath: settingsPath),
           let data = try? Data(contentsOf: settingsURL),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            settings = json
        }

        // Read existing hooks
        var hooks = settings["hooks"] as? [String: Any] ?? [:]

        let command = hookScriptPath + " --source claude"
        let ourMarker = "vibe-atoll"  // identify our hook entries

        for event in hookEvents {
            var eventHooks = hooks[event] as? [[String: Any]] ?? []

            // Check if we already have our hook installed
            let alreadyInstalled = eventHooks.contains { entry in
                if let hookList = entry["hooks"] as? [[String: Any]] {
                    return hookList.contains { h in
                        (h["command"] as? String)?.contains(ourMarker) == true
                    }
                }
                return false
            }

            if !alreadyInstalled {
                var hookEntry: [String: Any] = [
                    "hooks": [
                        [
                            "type": "command",
                            "command": command
                        ] as [String: Any]
                    ]
                ]

                // Events that match all tools need a matcher
                let needsMatcher = ["PreToolUse", "PostToolUse", "PermissionRequest", "Notification"]
                if needsMatcher.contains(event) {
                    hookEntry["matcher"] = "*"
                }

                // PermissionRequest needs a long timeout
                if event == "PermissionRequest" {
                    var hookDef = (hookEntry["hooks"] as! [[String: Any]])[0]
                    hookDef["timeout"] = 86400
                    hookEntry["hooks"] = [hookDef]
                }

                eventHooks.append(hookEntry)
            }

            hooks[event] = eventHooks
        }

        settings["hooks"] = hooks

        // Write back
        if let data = try? JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys]
        ) {
            try? data.write(to: settingsURL)
            print("[HookInstaller] Updated Claude Code settings at \(settingsPath)")
        }
    }

    private static func removeClaudeSettings() {
        let fm = FileManager.default
        let settingsURL = URL(fileURLWithPath: settingsPath)

        guard fm.fileExists(atPath: settingsPath),
              let data = try? Data(contentsOf: settingsURL),
              var settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var hooks = settings["hooks"] as? [String: Any] else { return }

        let ourMarker = "vibe-atoll"

        for event in hookEvents {
            guard var eventHooks = hooks[event] as? [[String: Any]] else { continue }

            eventHooks.removeAll { entry in
                if let hookList = entry["hooks"] as? [[String: Any]] {
                    return hookList.contains { h in
                        (h["command"] as? String)?.contains(ourMarker) == true
                    }
                }
                return false
            }

            if eventHooks.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = eventHooks
            }
        }

        settings["hooks"] = hooks

        if let data = try? JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys]
        ) {
            try? data.write(to: settingsURL)
            print("[HookInstaller] Removed our hooks from Claude Code settings")
        }
    }
}

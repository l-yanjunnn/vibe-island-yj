import AppKit

/// Jumps to the terminal tab/window for a given session
enum TerminalJumper {

    static func jump(to session: Session) {
        let cwd = session.projectPath
        let projectName = session.name  // last path component, e.g. "Claude_YJ"
        guard !projectName.isEmpty else { return }

        if isAppRunning("com.googlecode.iterm2") {
            jumpITerm2(projectName: projectName, cwd: cwd)
        } else if isAppRunning("com.apple.Terminal") {
            jumpTerminalApp(projectName: projectName)
        } else if isAppRunning("com.microsoft.VSCode") {
            jumpGenericApp("Visual Studio Code")
        } else if isAppRunning("com.todesktop.230313mzl4w4u92") {
            jumpGenericApp("Cursor")
        } else {
            jumpITerm2(projectName: projectName, cwd: cwd)
        }
    }

    // MARK: - iTerm2 — match by tab/session name

    private static func jumpITerm2(projectName: String, cwd: String) {
        // Strategy: search all sessions for one whose name or window name contains the project name.
        // iTerm2 tab titles look like "✳ Claude Code (node)" or "✳ ProjectName (node)".
        // The session name or window name should contain the project folder name.
        let script = """
        tell application "iTerm2"
            activate
            set targetName to "\(escape(projectName))"
            set targetCwd to "\(escape(cwd))"

            -- Strategy 1: match by session name containing project name
            repeat with w in windows
                repeat with t in tabs of w
                    repeat with s in sessions of t
                        set sName to name of s
                        if sName contains targetName then
                            select t
                            tell s to select
                            set index of w to 1
                            return "found by name"
                        end if
                    end repeat
                end repeat
            end repeat

            -- Strategy 2: match by window name containing project name
            repeat with w in windows
                set wName to name of w
                if wName contains targetName then
                    set index of w to 1
                    -- Select the first tab
                    select first tab of w
                    return "found by window"
                end if
            end repeat

            -- Strategy 3: match by cwd in session name (path might appear in title)
            set cwdParts to my splitPath(targetCwd)
            repeat with w in windows
                repeat with t in tabs of w
                    repeat with s in sessions of t
                        set sName to name of s
                        repeat with part in cwdParts
                            if sName contains (part as text) then
                                select t
                                tell s to select
                                set index of w to 1
                                return "found by path part"
                            end if
                        end repeat
                    end repeat
                end repeat
            end repeat

            return "not found"
        end tell

        on splitPath(thePath)
            set oldDelim to AppleScript's text item delimiters
            set AppleScript's text item delimiters to "/"
            set parts to text items of thePath
            set AppleScript's text item delimiters to oldDelim
            -- Return last 2 meaningful parts
            set result to {}
            repeat with i from (count of parts) to 1 by -1
                if (item i of parts) is not "" and (count of result) < 2 then
                    set end of result to item i of parts
                end if
            end repeat
            return result
        end splitPath
        """
        runAppleScript(script)
    }

    // MARK: - Terminal.app

    private static func jumpTerminalApp(projectName: String) {
        let script = """
        tell application "Terminal"
            activate
            set targetName to "\(escape(projectName))"
            repeat with w in windows
                repeat with t in tabs of w
                    set tabTitle to custom title of t
                    if tabTitle contains targetName then
                        set selected tab of w to t
                        set index of w to 1
                        return "found"
                    end if
                end repeat
            end repeat
            return "not found"
        end tell
        """
        runAppleScript(script)
    }

    // MARK: - Generic app (just activate)

    private static func jumpGenericApp(_ appName: String) {
        let script = """
        tell application "\(appName)"
            activate
        end tell
        """
        runAppleScript(script)
    }

    // MARK: - Helpers

    private static func isAppRunning(_ bundleId: String) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first != nil
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
         .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            if let script = NSAppleScript(source: source) {
                var error: NSDictionary?
                let result = script.executeAndReturnError(&error)
                if let error {
                    print("[TerminalJumper] Error: \(error)")
                } else {
                    print("[TerminalJumper] Result: \(result.stringValue ?? "ok")")
                }
            }
        }
    }
}

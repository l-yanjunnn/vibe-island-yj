import Foundation

/// Unix Domain Socket server that receives hook events from Claude Code
class SocketServer {
    static let socketPath = "/tmp/vibe-island-yj.sock"

    private var serverSocket: Int32 = -1
    private var isRunning = false
    private let onEvent: (HookEvent) -> Void

    init(onEvent: @escaping (HookEvent) -> Void) {
        self.onEvent = onEvent
    }

    func start() {
        // Clean up stale socket
        unlink(SocketServer.socketPath)

        serverSocket = socket(AF_UNIX, SOCK_STREAM, 0)
        guard serverSocket >= 0 else {
            print("[SocketServer] Failed to create socket: \(errno)")
            return
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = SocketServer.socketPath.utf8CString
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            let raw = UnsafeMutableRawPointer(ptr)
            pathBytes.withUnsafeBufferPointer { buf in
                raw.copyMemory(from: buf.baseAddress!, byteCount: min(buf.count, 104))
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(serverSocket, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            print("[SocketServer] Bind failed: \(errno)")
            close(serverSocket)
            return
        }

        guard listen(serverSocket, 16) == 0 else {
            print("[SocketServer] Listen failed: \(errno)")
            close(serverSocket)
            return
        }

        isRunning = true
        print("[SocketServer] Listening on \(SocketServer.socketPath)")

        // Accept connections on background queue
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.acceptLoop()
        }
    }

    func stop() {
        isRunning = false
        if serverSocket >= 0 {
            close(serverSocket)
            serverSocket = -1
        }
        unlink(SocketServer.socketPath)
    }

    // MARK: - Accept loop

    private func acceptLoop() {
        while isRunning {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)

            let clientSocket = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    accept(serverSocket, sockPtr, &clientLen)
                }
            }

            guard clientSocket >= 0 else {
                if isRunning { print("[SocketServer] Accept error: \(errno)") }
                break
            }

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handleClient(clientSocket)
            }
        }
    }

    private func handleClient(_ clientSocket: Int32) {
        defer { close(clientSocket) }

        var data = Data()
        let bufferSize = 8192
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }

        while true {
            let bytesRead = read(clientSocket, buffer, bufferSize)
            if bytesRead <= 0 { break }
            data.append(buffer, count: bytesRead)
        }

        guard !data.isEmpty else { return }

        // Parse JSON
        do {
            let event = try JSONDecoder().decode(HookEvent.self, from: data)
            DispatchQueue.main.async { [weak self] in
                self?.onEvent(event)
            }
        } catch {
            // Try line-by-line (multiple JSON objects)
            let text = String(data: data, encoding: .utf8) ?? ""
            for line in text.components(separatedBy: "\n") where !line.isEmpty {
                if let lineData = line.data(using: .utf8),
                   let event = try? JSONDecoder().decode(HookEvent.self, from: lineData) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onEvent(event)
                    }
                }
            }
        }
    }
}

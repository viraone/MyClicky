import AppKit
import Foundation
import Network

/// The text rules of the YouTube Desktop remote, kept pure so they can be tested.
enum YouTubeDesktopWire {
    static let socketPath = NSHomeDirectory() + "/Library/Caches/youtubedesktop-remote.sock"
    static let appPath = "/Applications/YouTube Desktop.app"
    /// Sent to the tablet when YouTube Desktop is not running (or just went away).
    static let closedLine = "YTD_STATE CLOSED 0 0"

    enum Step: Equatable {
        case open
        case forward(String)
        case ignore
    }

    /// What to do with the text that followed "YTD " on a line from the tablet.
    static func step(for action: String) -> Step {
        var text = action
        text = text.replacingOccurrences(of: "\n", with: " ")
        text = text.replacingOccurrences(of: "\r", with: " ")
        text = text.trimmingCharacters(in: .whitespaces)

        if text.isEmpty {
            return .ignore
        }
        if text == "OPEN" {
            return .open
        }
        return .forward(String(text.prefix(300)))
    }

    /// "STATE PLAYING 12 300 Title" from the app becomes "YTD_STATE PLAYING 12 300 Title" for the tablet; anything else is nil.
    static func tabletLine(fromAppLine line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("STATE ") {
            return "YTD_" + trimmed
        }
        return nil
    }

    /// Removes every complete line (ended by a newline byte, value 10) from the front of buffer and returns them as strings, trimmed, without empty ones. What is left in buffer is the unfinished last line.
    static func takeLines(from buffer: inout Data) -> [String] {
        var result: [String] = []
        while let newlineIndex = buffer.firstIndex(of: 10) {
            let lineData = buffer[buffer.startIndex..<newlineIndex]
            let line = String(decoding: lineData, as: UTF8.self)
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                result.append(trimmed)
            }
            buffer = Data(buffer[buffer.index(after: newlineIndex)...])
        }
        return result
    }
}

/// Peeky's link to the YouTube Desktop app: a Unix socket in the user's Caches folder (local to this Mac only).
@MainActor
final class YouTubeDesktopLink {
    static let shared = YouTubeDesktopLink()

    private var connection: NWConnection?
    private var ready = false
    private var pending: [String] = []
    private var reply: (@MainActor (String) -> Void)?

    /// Handles the text after "YTD " from the tablet. `reply` is kept and called with every line meant for the tablet.
    func handle(_ action: String, reply: @escaping @MainActor (String) -> Void) {
        self.reply = reply
        switch YouTubeDesktopWire.step(for: action) {
        case .ignore:
            return
        case .forward(let line):
            send(line)
        case .open:
            if !FileManager.default.fileExists(atPath: YouTubeDesktopWire.appPath) {
                reply("STATUS_QUIET YouTube Desktop is not in the Applications folder")
                return
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: YouTubeDesktopWire.appPath))
            for delay in [2.0, 4.0, 7.0] {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    self?.helloIfNeeded()
                }
            }
        }
    }

    private func helloIfNeeded() {
        if !ready {
            send("HELLO")
        }
    }

    private func send(_ line: String) {
        if ready, let connection = connection {
            connection.send(content: Data((line + "\n").utf8), completion: .contentProcessed { _ in })
        } else {
            pending.append(line)
            if pending.count > 5 {
                pending.removeFirst()
            }
            connect()
        }
    }

    private func connect() {
        guard connection == nil else { return }
        if !FileManager.default.fileExists(atPath: YouTubeDesktopWire.socketPath) {
            pending.removeAll()
            reply?(YouTubeDesktopWire.closedLine)
            return
        }
        let c = NWConnection(to: NWEndpoint.unix(path: YouTubeDesktopWire.socketPath), using: .tcp)
        connection = c
        c.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                self?.stateChanged(state, on: c)
            }
        }
        c.start(queue: .main)
    }

    private func stateChanged(_ state: NWConnection.State, on c: NWConnection) {
        guard connection === c else { return }
        switch state {
        case .ready:
            ready = true
            for line in pending {
                connection?.send(content: Data((line + "\n").utf8), completion: .contentProcessed { _ in })
            }
            pending.removeAll()
            receive(on: c, buffer: Data())
        case .waiting:
            c.cancel()
            drop()
        case .failed, .cancelled:
            drop()
        default:
            break
        }
    }

    private func drop() {
        connection = nil
        ready = false
        pending.removeAll()
        reply?(YouTubeDesktopWire.closedLine)
    }

    private func receive(on c: NWConnection, buffer: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self, self.connection === c else { return }
                var buffer = buffer
                if let data {
                    buffer.append(data)
                    for line in YouTubeDesktopWire.takeLines(from: &buffer) {
                        if let out = YouTubeDesktopWire.tabletLine(fromAppLine: line) {
                            self.reply?(out)
                        }
                    }
                }
                if isComplete || error != nil {
                    c.cancel()
                    self.drop()
                } else {
                    self.receive(on: c, buffer: buffer)
                }
            }
        }
    }
}

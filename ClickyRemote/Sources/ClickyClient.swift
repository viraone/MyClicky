import Foundation
import Network
import AVFoundation

/// Finds the MyClicky Mac app on the local network via Bonjour
/// (_clicky._tcp) and sends it newline-terminated text commands.
@MainActor
final class ClickyClient: ObservableObject {
    enum Status: Equatable {
        case searching
        case connected
        case failed(String)
    }

    @Published var status: Status = .searching
    /// Gmail's unread count on the Mac (from its browser tab title). 0 = none.
    @Published var gmailUnread = 0
    /// Outcome of the last Shopify command as reported by the Mac.
    var onShopifyStatus: ((_ message: String, _ ok: Bool) -> Void)?

    /// A Shopify page as read from Chrome on the Mac — the same columns and
    /// rows the desktop shows, so the phone can mirror it.
    struct ShopifyTable: Decodable, Equatable {
        struct Row: Decodable, Equatable {
            /// One value per header, in the desktop's column order.
            let cells: [String]
            /// That row's admin link, e.g. `/store/purrified-air/orders/123`.
            let href: String
        }
        /// Which section the table belongs to (Orders, Drafts, …).
        let section: String
        let headers: [String]
        let rows: [Row]
    }

    /// Latest table per section, so switching tabs shows that tab's own rows.
    @Published var shopifyTables: [String: ShopifyTable] = [:]
    /// Read failures per section (no admin tab, JS blocked, …).
    @Published var shopifyTableErrors: [String: String] = [:]
    /// Sections whose page opened in Chrome but isn't a table — a dashboard,
    /// cards or a chart. Kept apart from `shopifyTableErrors`: this is a
    /// normal outcome, not a failure.
    @Published var shopifyTableNone: Set<String> = []
    /// Outcome of the last SAVE_PHOTO command as reported by the Mac.
    var onSavePhotoStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Result of the last QWEN PASTE command as reported by the Mac.
    var onQwenPasteStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Outcome of the last PEEKY_CAPTURE command as reported by the Mac.
    var onPeekyCaptureStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Outcome of the last SCREENSHOT CHROME command as reported by the Mac.
    /// Shown as a toast rather than spoken.
    var onScreenshotStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Outcome of the last CLAUDE PASTE command as reported by the Mac:
    /// the clipboard image sent into the Claude desktop app, or why not.
    var onClaudePasteStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// One step of a running STACK ON/OFF, as streamed from the Mac.
    struct StackStep: Identifiable, Equatable {
        var id: String { label }
        let label: String
        var state: String
        var detail: String
    }
    /// The local coding stack: ON, OFF, or BUSY while a command runs.
    @Published var stackPower = "OFF"
    /// The project the Mac's Qwen server is working for (empty for nobody).
    @Published var stackProject = ""
    /// The project of the chat in front in the Mac's Claude app (empty when
    /// that chat is not in a known project).
    @Published var stackFront = ""
    /// Steps of the running stack command, in the order they first appeared.
    @Published var stackSteps: [StackStep] = []
    /// Outcome of the last STACK command as reported by the Mac.
    var onStackStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Outcome of the last COPY AI CHAT command as reported by the Mac: the
    /// newest NoCap Edit reply is on the Mac clipboard, or why it is not.
    var onCopyAIChatStatus: ((_ message: String, _ ok: Bool) -> Void)?
    /// Whether the browser window playing YouTube is currently minimized —
    /// drives the Collapse/Expand label on the YouTube pad.
    @Published var youtubeCollapsed = false
    /// Whether a Keynote slideshow is running on the Mac — flips the
    /// Keynote pad's centre button between PLAY and NEXT.
    @Published var keynotePlaying = false
    /// The CLASS tab: the Mac records its own input (the class mic); the
    /// phone only starts and stops it and shows what the Mac reports.
    @Published var classRecording = false
    @Published var classLevel = 0          // 0-100, while recording
    @Published var classElapsed = 0        // seconds, while recording
    @Published var classDevice = ""        // the Mac's current input, e.g. the mic receiver
    @Published var classLastFile = ""      // last saved recording's file name
    @Published var classError: String?     // why the last START failed
    /// Displays attached to the Mac, and which one (1-based) Peeky is on —
    /// 0 when its panel is hidden. Straight from the Mac's `SCREENS` line.
    @Published var screenCount = 1
    @Published var currentScreen = 0
    /// Current Mac panel layout, acknowledged after a remote layout command.
    @Published var peekyLayout = "HIDDEN"

    /// The film on the Mac's Peeky Code Doc tab, mirrored from DOC_STATE.
    struct DocState: Equatable {
        var title = ""
        /// NONE, PLAYING or PAUSED.
        var state = "NONE"
        var position = 0.0
        var duration = 0.0
        var chapter = ""
        var codeRef = ""
        /// IDLE, LISTENING, THINKING, ANSWERED or FAILED.
        var askPhase = "IDLE"
        var suggestions: [String] = []

        var showing: Bool { state != "NONE" }
        var playing: Bool { state == "PLAYING" }
        var timecode: String {
            let t = Int(position.rounded())
            return String(format: "%d:%02d", t / 60, t % 60)
        }
        var durationCode: String {
            let t = Int(duration.rounded())
            return String(format: "%d:%02d", t / 60, t % 60)
        }
        var momentLabel: String {
            let what = chapter.isEmpty ? title : chapter
            return what.isEmpty ? timecode : "\(timecode) · \(what)"
        }
    }
    @Published var doc = DocState()

    /// The project on the Mac's Peeky Video tab, mirrored from VIDEO_STATE.
    struct VideoState: Equatable {
        var project = ""
        /// NONE (no project open), PLAYING or PAUSED.
        var state = "NONE"
        var position = 0.0
        var duration = 0.0
        var clipName = ""
        var clipIndex = 0
        var clipCount = 0
        var zoom = 1.0
        var hasCaptions = false
        /// IDLE, IMPORTING, TRANSCRIBING, TRANSLATING, SUBTITLED, EXPORTING, EXPORTED or FAILED.
        var phase = "IDLE"

        var open: Bool { state != "NONE" }
        var playing: Bool { state == "PLAYING" }
        var busy: Bool { phase == "IMPORTING" || phase == "TRANSCRIBING" || phase == "TRANSLATING" || phase == "EXPORTING" }
        /// m:ss.ff — frames matter when you're nudging a cut.
        var timecode: String { Self.code(position) }
        var durationCode: String { Self.code(duration) }
        static func code(_ t: Double) -> String {
            let whole = Int(t), frames = Int(((t - Double(whole)) * 30).rounded())
            return String(format: "%d:%02d.%02d", whole / 60, whole % 60, min(frames, 29))
        }
    }
    @Published var video = VideoState()
    /// Peeky's last answer about the paused frame.
    @Published var docAnswer = ""
    /// Films the Mac can start with DOC PLAY_RECENT <index>, newest first.
    @Published var docRecent: [String] = []

    /// Progress of an in-flight DO command, or a READ description — shown in
    /// large text and spoken aloud by TALK mode.
    @Published var talkMessage = ""
    /// An irreversible DO step waiting on a yes/no answer. `sendTo` is set
    /// when the step is a message about to go out — the card then reads
    /// Cancel / Send and names the recipient.
    @Published var pendingConfirm: PendingConfirm?

    struct PendingConfirm: Equatable {
        let id: String
        let question: String
        var sendTo: String? = nil
        /// Set for a staged terminal line: the card reads Cancel / Run.
        var runIn: String? = nil
    }
    /// A pick-one prompt from the Mac (e.g. two contacts match a spoken name).
    @Published var pendingChoice: PendingChoice?

    struct PendingChoice: Equatable {
        let id: String
        let question: String
        let options: [String]
    }

    private var browser: NWBrowser?
    private var connection: NWConnection?
    /// Most recent set of discovered Mac endpoints, kept for reconnects.
    private var knownEndpoints: [NWEndpoint] = []
    private var heartbeat: Task<Void, Never>?
    private var waitingTimeout: Task<Void, Never>?
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var documentaryAudioPlayer: AVAudioPlayer?
    private var documentaryReadoutEnabled = false

    func start() {
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: "_clicky._tcp", domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                guard let self else { return }
                self.knownEndpoints = results.map(\.endpoint)
                if self.connection == nil, let endpoint = self.knownEndpoints.first {
                    self.connect(to: endpoint)
                }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                if case .failed(let error) = state {
                    self.status = .failed(error.localizedDescription)
                    // A failed browser never delivers another result. Leaving
                    // it failed strands the remote until the app is force
                    // quit — so tear it down and start discovery again.
                    self.browser?.cancel()
                    self.browser = nil
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    self.start()
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    private func connect(to endpoint: NWEndpoint) {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        // Notice a dead peer rather than waiting for a write to fail.
        if let tcp = params.defaultProtocolStack.internetProtocol as? NWProtocolTCP.Options {
            tcp.enableKeepalive = true
            tcp.keepaliveIdle = 5
            tcp.keepaliveInterval = 3
            tcp.keepaliveCount = 2
        }
        let connection = NWConnection(to: endpoint, using: params)
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                switch state {
                case .ready:
                    self.waitingTimeout?.cancel()
                    self.waitingTimeout = nil
                    self.status = .connected
                    self.startHeartbeat()
                case .failed, .cancelled:
                    self.connection = nil
                    self.status = .searching
                    self.scheduleReconnect()
                case .waiting:
                    // `.waiting` is normal and usually brief — it's where a
                    // connection sits while Bonjour resolves and the interface
                    // comes up. Cancelling on sight (which this used to do)
                    // kills every attempt before it can reach .ready and the
                    // remote never connects at all. It only means trouble if
                    // it *stays* waiting, so give it a grace period.
                    self.status = .searching
                    self.scheduleWaitingTimeout()
                default:
                    break
                }
            }
        }
        connection.start(queue: .main)
        self.connection = connection
        receive(on: connection, buffer: Data())
    }

    /// Fires for each line the Mac sends back that isn't handled here (e.g. "STOP").
    var onMacMessage: ((String) -> Void)?

    /// Buffers raw bytes rather than decoded text: a long line — the Shopify
    /// tables run to tens of kilobytes — can arrive split mid-character, and
    /// decoding each chunk on its own would drop the whole chunk.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self else { return }
                var buffer = buffer
                if let data {
                    buffer.append(data)
                    while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                        let lineData = buffer[buffer.startIndex..<newline]
                        buffer = Data(buffer[buffer.index(after: newline)...])
                        let line = String(decoding: lineData, as: UTF8.self)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if line.hasPrefix("GMAIL_UNREAD ") {
                            self.gmailUnread = Int(line.dropFirst(13).trimmingCharacters(in: .whitespaces)) ?? 0
                        } else if line.hasPrefix("SHOPIFY_TABLE_NONE ") {
                            // SHOPIFY_TABLE_NONE <section>; the page opened in
                            // Chrome but holds no grid to mirror.
                            let section = String(line.dropFirst(19))
                                .trimmingCharacters(in: .whitespaces)
                            if !section.isEmpty {
                                self.shopifyTableNone.insert(section)
                                self.shopifyTables[section] = nil
                                self.shopifyTableErrors[section] = nil
                            }
                        } else if line.hasPrefix("SHOPIFY_TABLE_FAIL ") {
                            // SHOPIFY_TABLE_FAIL <section>\t<message>
                            let parts = String(line.dropFirst(19))
                                .split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 {
                                self.shopifyTableErrors[parts[0]] = parts[1]
                                self.shopifyTableNone.remove(parts[0])
                            }
                        } else if line.hasPrefix("SHOPIFY_TABLE ") {
                            let base64 = String(line.dropFirst(14)).trimmingCharacters(in: .whitespaces)
                            if let data = Data(base64Encoded: base64),
                               let table = try? JSONDecoder().decode(ShopifyTable.self, from: data) {
                                self.shopifyTables[table.section] = table
                                self.shopifyTableErrors[table.section] = nil
                                self.shopifyTableNone.remove(table.section)
                            }
                        } else if line.hasPrefix("SHOPIFY_STATUS ") {
                            let parts = line.dropFirst(15).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onShopifyStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("SAVE_PHOTO_STATUS ") {
                            let parts = line.dropFirst(18).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onSavePhotoStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("QWEN_PASTE_STATUS ") {
                            let parts = line.dropFirst(18).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onQwenPasteStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("PEEKY_CAPTURE_STATUS ") {
                            let parts = line.dropFirst(21).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onPeekyCaptureStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("SCREENSHOT_STATUS ") {
                            let parts = line.dropFirst(18).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onScreenshotStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("CLAUDE_PASTE_STATUS ") {
                            let parts = line.dropFirst(20).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onClaudePasteStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("STACK_STEP ") {
                            // STACK_STEP <state>\t<label>\t<detail>
                            let parts = line.dropFirst(11)
                                .split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
                                .map(String.init)
                            if parts.count == 3 {
                                if let index = self.stackSteps.firstIndex(where: { $0.label == parts[1] }) {
                                    self.stackSteps[index].state = parts[0]
                                    self.stackSteps[index].detail = parts[2]
                                } else {
                                    self.stackSteps.append(StackStep(label: parts[1], state: parts[0], detail: parts[2]))
                                }
                            }
                        } else if line.hasPrefix("STACK_STATE ") {
                            // STACK_STATE <power> <ok>\t<project>\t<message>
                            let parts = line.dropFirst(12)
                                .split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
                                .map(String.init)
                            let head = parts.first?.split(separator: " ").map(String.init) ?? []
                            if head.count >= 2 {
                                self.stackPower = head[0]
                                self.stackProject = parts.count > 1 ? parts[1] : ""
                                // A new run starts: forget the last run's rows.
                                if head[0] == "BUSY" { self.stackSteps = [] }
                                let message = parts.count > 2 ? parts[2] : ""
                                if !message.isEmpty { self.onStackStatus?(message, head[1] == "OK") }
                            }
                        } else if line.hasPrefix("STACK_FRONT") {
                            // STACK_FRONT\t<project> (empty when unknown); the
                            // line trim above removes the tab when it is empty.
                            self.stackFront = String(line.dropFirst(11))
                                .trimmingCharacters(in: CharacterSet(charactersIn: "\t"))
                        } else if line.hasPrefix("COPY_AI_CHAT_STATUS ") {
                            let parts = line.dropFirst(20).split(separator: "\t", maxSplits: 1).map(String.init)
                            if parts.count == 2 { self.onCopyAIChatStatus?(parts[1], parts[0] == "OK") }
                        } else if line.hasPrefix("SCREENS ") {
                            let parts = line.dropFirst(8).split(separator: " ").compactMap { Int($0) }
                            if parts.count == 2 {
                                self.screenCount = max(1, parts[0])
                                self.currentScreen = parts[1]
                            }
                        } else if line.hasPrefix("PEEKY_LAYOUT ") {
                            self.peekyLayout = String(line.dropFirst(13))
                        } else if line.hasPrefix("DOC_STATE ") {
                            let f = line.dropFirst(10).split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                            if f.count >= 8 {
                                var d = DocState()
                                d.title = f[0]
                                d.state = f[1]
                                d.position = Double(f[2]) ?? 0
                                d.duration = Double(f[3]) ?? 0
                                d.chapter = f[4]
                                d.codeRef = f[5]
                                d.askPhase = f[6]
                                d.suggestions = f[7].split(separator: "|").map(String.init).filter { !$0.isEmpty }
                                if d.askPhase == "IDLE" || d.askPhase == "LISTENING" || d.askPhase == "THINKING", !d.showing || self.doc.title != d.title {
                                    self.docAnswer = ""
                                }
                                self.doc = d
                            }
                        } else if line.hasPrefix("DOC_ANSWER ") {
                            let text = String(line.dropFirst(11)).replacingOccurrences(of: "\u{2028}", with: "\n")
                            self.docAnswer = text
                        } else if line.hasPrefix("DOC_AUDIO ") {
                            let encoded = String(line.dropFirst(10))
                            if self.documentaryReadoutEnabled, let audio = Data(base64Encoded: encoded) {
                                self.playDocumentaryAudio(audio)
                            }
                        } else if line.hasPrefix("DOC_RECENT ") {
                            self.docRecent = line.dropFirst(11).split(separator: "|").map(String.init).filter { !$0.isEmpty }
                        } else if line.hasPrefix("VIDEO_STATE ") {
                            let f = line.dropFirst(12).split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                            if f.count >= 10 {
                                var v = VideoState()
                                v.project = f[0]
                                v.state = f[1]
                                v.position = Double(f[2]) ?? 0
                                v.duration = Double(f[3]) ?? 0
                                v.clipName = f[4]
                                v.clipIndex = Int(f[5]) ?? 0
                                v.clipCount = Int(f[6]) ?? 0
                                v.zoom = Double(f[7]) ?? 1
                                v.hasCaptions = f[8] == "1"
                                v.phase = f[9]
                                self.video = v
                            }
                        } else if line.hasPrefix("YOUTUBE_STATE ") {
                            self.youtubeCollapsed = line.dropFirst(14).trimmingCharacters(in: .whitespaces) == "COLLAPSED"
                        } else if line.hasPrefix("KEYNOTE_STATE ") {
                            self.keynotePlaying = line.dropFirst(14).trimmingCharacters(in: .whitespaces) == "PLAYING"
                        } else if line.hasPrefix("CLASSREC_STATE ") {
                            let f = line.dropFirst(15).components(separatedBy: "\t")
                            switch f.first ?? "" {
                            case "RECORDING":
                                self.classRecording = true
                                self.classError = nil
                                if f.count > 1 { self.classDevice = f[1] }
                            case "IDLE":
                                self.classRecording = false
                                self.classLevel = 0
                                self.classError = nil
                                if f.count > 1 { self.classDevice = f[1] }
                                if f.count > 2, !f[2].isEmpty { self.classLastFile = f[2] }
                            default:
                                self.classRecording = false
                                self.classLevel = 0
                                self.classError = f.count > 1 ? f[1] : "Couldn't record"
                            }
                        } else if line.hasPrefix("CLASSREC_LEVEL ") {
                            let f = line.dropFirst(15).components(separatedBy: "\t")
                            self.classLevel = Int(f.first ?? "") ?? 0
                            if f.count > 1 { self.classElapsed = Int(f[1]) ?? self.classElapsed }
                        } else if line.hasPrefix("STATUS ") {
                            let text = String(line.dropFirst(7))
                            self.talkMessage = text
                            self.speak(text)
                        } else if line.hasPrefix("STATUS_QUIET ") {
                            // Shown, not spoken: dictation is in progress and
                            // the mic would hear the phone talking.
                            self.talkMessage = String(line.dropFirst(13))
                        } else if line.hasPrefix("READ ") {
                            let text = String(line.dropFirst(5))
                            self.talkMessage = text
                            self.speak(text)
                        } else if line.hasPrefix("CONFIRM ") {
                            // CONFIRM <id>\t<question>[\tSEND\t<recipient>]; newlines
                            // inside a field arrive folded as U+2028.
                            let parts = line.dropFirst(8).split(separator: "\t", omittingEmptySubsequences: false)
                                .map { String($0).replacingOccurrences(of: "\u{2028}", with: "\n") }
                            if parts.count >= 2 {
                                let sendTo = (parts.count >= 4 && parts[2] == "SEND") ? parts[3] : nil
                                let runIn = (parts.count >= 4 && parts[2] == "RUN") ? parts[3] : nil
                                self.pendingConfirm = PendingConfirm(id: parts[0], question: parts[1], sendTo: sendTo, runIn: runIn)
                                if let sendTo {
                                    self.speak("Send this message to \(sendTo)?")
                                } else if let runIn {
                                    self.speak("Run this in \(runIn)?")
                                } else {
                                    self.speak(parts[1].components(separatedBy: "\n\n").first ?? parts[1])
                                }
                            }
                        } else if line.hasPrefix("CONFIRM_DONE ") {
                            // Resolved elsewhere (e.g. answered on the Mac's own
                            // panel) — clear a stale prompt if it's still up.
                            let id = line.dropFirst(13).split(separator: "\t", maxSplits: 1).map(String.init).first ?? ""
                            if self.pendingConfirm?.id == id { self.pendingConfirm = nil }
                        } else if line.hasPrefix("CHOOSE ") {
                            let parts = line.dropFirst(7).split(separator: "\t", maxSplits: 2).map(String.init)
                            if parts.count == 3 {
                                let options = parts[2].split(separator: "|").map(String.init)
                                self.pendingChoice = PendingChoice(id: parts[0], question: parts[1], options: options)
                                self.speak(parts[1] + " " + options.joined(separator: ", or "))
                            }
                        } else if line.hasPrefix("CHOOSE_DONE ") {
                            let id = String(line.dropFirst(12)).trimmingCharacters(in: .whitespaces)
                            if self.pendingChoice?.id == id { self.pendingChoice = nil }
                        } else if !line.isEmpty {
                            self.onMacMessage?(line)
                        }
                    }
                }
                if isComplete || error != nil {
                    connection.cancel()
                } else if self.connection === connection {
                    self.receive(on: connection, buffer: buffer)
                }
            }
        }
    }

    /// Retries the most recently discovered endpoint after a short delay
    /// (e.g. when the Mac app was restarted).
    /// Gives a `.waiting` connection a few seconds to sort itself out before
    /// treating the peer as gone. Only armed once per wait, so repeated
    /// `.waiting` callbacks can't keep pushing the deadline out forever.
    private func scheduleWaitingTimeout() {
        guard waitingTimeout == nil else { return }
        waitingTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self, !Task.isCancelled else { return }
            self.waitingTimeout = nil
            self.connection?.cancel()
            self.connection = nil
            self.scheduleReconnect()
        }
    }

    /// Re-establishes everything after the app comes back to the foreground.
    ///
    /// iOS suspends the app when the phone is put down, and tears the socket
    /// down with it — but `start()` only ever ran once at launch, and the
    /// suspended app's timers don't run either, so nothing noticed. The remote
    /// woke up still showing "Mac linked" and swallowed the first TALK press.
    /// A full reset costs about a second and is worth it on a remote control.
    func resume() {
        heartbeat?.cancel()
        heartbeat = nil
        waitingTimeout?.cancel()
        waitingTimeout = nil
        connection?.cancel()
        connection = nil
        browser?.cancel()
        browser = nil
        status = .searching
        start()
    }

    /// Pokes the Mac every few seconds so a dead socket surfaces on its own.
    ///
    /// Without this the connection sits in `.ready` long after the Mac app has
    /// gone, and the phone keeps showing "Mac linked". The failure only
    /// surfaces when something is actually sent — so the first TALK press
    /// after a Mac restart is swallowed, and only the second one works. The
    /// Mac ignores lines it doesn't recognise, so this costs nothing there.
    private func startHeartbeat() {
        heartbeat?.cancel()
        heartbeat = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard let self, self.connection != nil else { return }
                self.send("PING")
            }
        }
    }

    /// Keeps trying until it's back, rather than once.
    ///
    /// The single attempt this replaces gave up whenever no endpoint had been
    /// discovered yet — which is exactly the situation right after the Mac app
    /// restarts, the case it existed for. The remote then looked alive but was
    /// deaf until REFRESH was tapped by hand.
    private func scheduleReconnect(attempt: Int = 0) {
        Task { @MainActor in
            let seconds = min(8.0, 0.5 * pow(2.0, Double(attempt)))
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard connection == nil else { return }
            if let endpoint = knownEndpoints.first {
                connect(to: endpoint)
            } else if attempt < 10 {
                scheduleReconnect(attempt: attempt + 1)
            } else {
                // Nothing found for a while — the browser itself may be stale.
                browser?.cancel()
                browser = nil
                start()
            }
        }
    }

    /// Bumped each time a key is tapped while the Mac isn't linked, so the
    /// view can buzz and say so. Left alone the tap just vanished — the
    /// remote sat "linked" to a Mac that had been rebuilt hours earlier and
    /// every button looked dead, with nothing to say why.
    @Published var unlinkedSends = 0
    private var lastUnlinkedNudge = Date.distantPast

    func send(_ command: String) {
        guard let connection, status == .connected else {
            if command != "PING" { reportUnlinkedSend() }
            return
        }
        let data = Data((command + "\n").utf8)
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            if error != nil {
                Task { @MainActor in
                    self?.connection?.cancel()
                }
            }
        })
    }

    /// A key tapped with no Mac on the line: tell the view, and give the link
    /// a fresh start — the same reset as coming back from the background,
    /// at most once every few seconds however fast the keys are tapped.
    private func reportUnlinkedSend() {
        unlinkedSends += 1
        // An attempt already under way is left to finish; restarting it
        // on every tap would only push the link further out.
        guard connection == nil, Date().timeIntervalSince(lastUnlinkedNudge) > 3 else { return }
        lastUnlinkedNudge = Date()
        resume()
    }

    /// Speaks a STATUS/READ/CONFIRM message aloud for low-vision users.
    private func speak(_ text: String) {
        guard !text.isEmpty else { return }
        speechSynthesizer.speak(AVSpeechUtterance(string: text))
    }

    /// Documentary answers use the film's rendered narrator, never the
    /// phone's system TTS voice. This is opt-in and defaults to silent.
    func setDocumentaryReadout(_ enabled: Bool) {
        documentaryReadoutEnabled = enabled
        if !enabled {
            documentaryAudioPlayer?.stop()
            documentaryAudioPlayer = nil
        }
        doc("READOUT \(enabled ? "ON" : "OFF")")
    }

    private func playDocumentaryAudio(_ data: Data) {
        do {
            documentaryAudioPlayer?.stop()
            documentaryAudioPlayer = try AVAudioPlayer(data: data)
            documentaryAudioPlayer?.prepareToPlay()
            documentaryAudioPlayer?.play()
        } catch {
            documentaryAudioPlayer = nil
        }
    }

    /// TALK mode: universal voice command — the Mac plans and executes it.
    func talk(_ utterance: String) { send("DO \(utterance)") }
    /// "What does it say?" — the Mac replies with READ <description>.
    func read() { send("READ") }
    /// Answers the current CONFIRM prompt, if any.
    func respondConfirm(_ confirmed: Bool) {
        guard let id = pendingConfirm?.id else { return }
        send(confirmed ? "CONFIRM_OK \(id)" : "CONFIRM_NO \(id)")
        pendingConfirm = nil
    }

    /// Answers the current CHOOSE prompt, if any; nil cancels.
    func respondChoice(_ index: Int?) {
        guard let id = pendingChoice?.id else { return }
        if let index { send("CHOOSE_OK \(id)\t\(index)") } else { send("CHOOSE_NO \(id)") }
        pendingChoice = nil
    }

    func show() { send("SHOW") }
    func listen() { send("LISTEN") }
    /// A TALK recording: the Mac runs each pause-separated command as it lands.
    func listenTalk() { send("LISTEN TALK") }
    /// Recording ended with nothing to send — take the Mac out of listening too.
    func stopListening() { send("STOP") }
    func collapse() { send("COLLAPSE") }
    /// Tuck Peeky into its corner dot — the panel header's "Minimize to corner" button.
    func minimize() { send("MINIMIZE") }
    /// Bring Peeky back out of the corner dot.
    func expand() { send("EXPAND") }
    /// Toggle Peeky's thin status strip without minimizing it to the corner dot.
    func toggleStrip() { send("STRIP") }
    /// Put Peeky (panel and pointer) on display n, 1-based.
    func screen(_ n: Int) { send("SCREEN \(n)") }
    func tab(_ name: String) { send("TAB \(name)") }
    func enter() { send("KEY ENTER") }
    func capture() { send("CAPTURE") }
    /// Full-resolution screenshot of the whole display Chrome's front window
    /// is on, left on the Mac clipboard as a PNG.
    func entireScreen() { send("SCREENSHOT CHROME") }
    func peekyCapture() { send("PEEKY_CAPTURE") }
    /// Sends the image on the Mac clipboard into the Claude desktop app's chat.
    /// With `autoSend` the Mac also presses Return; without it the picture is
    /// left in the chat box for the user to add a message and send.
    func claudePaste(autoSend: Bool) { send(autoSend ? "CLAUDE PASTE" : "CLAUDE PASTE ONLY") }
    /// Start the local coding stack on the Mac for the chat in front.
    func stackOn() { send("STACK ON") }
    /// Stop the whole local coding stack on the Mac.
    func stackOff() { send("STACK OFF") }
    /// Ask the Mac for the stack's current state.
    func stackStatus() { send("STACK STATUS") }
    /// COPY AI CHAT: the Mac presses "Copy reply" under the newest AI reply in
    /// the NoCap Edit app, leaving it on the Mac clipboard. The reply arrives
    /// as a COPY_AI_CHAT_STATUS line.
    func copyAIChat() { send("COPY AI CHAT") }
    func qwenPaste(autoSend: Bool) { send(autoSend ? "QWEN PASTE" : "QWEN PASTE ONLY") }
    /// QWEN SHOW: brings the Qwen chat tab in Chrome to the front, without pasting.
    func qwenShow() { send("QWEN SHOW") }
    /// TALK: the Mac presses the microphone button in the Claude desktop app
    /// (tap again to stop). The reply arrives as a CLAUDE_PASTE_STATUS line.
    func talk() { send("TALK") }
    func gmail(_ action: String) { send("GMAIL \(action)") }
    /// Peeky Video: transport, dial nudges and the editing buttons.
    func video(_ action: String) { send("VIDEO \(action)") }
    func youtube(_ action: String) { send("YOUTUBE \(action)") }
    /// Keynote clicker: play, next/previous, and the in-show toggles.
    func keynote(_ action: String) { send("KEYNOTE \(action)") }
    /// Class recording on the Mac: START, STOP, or STATUS.
    func classRec(_ action: String) { send("CLASSREC \(action)") }
    /// Shopify admin: a sidebar section name (Home, Orders, Online Store, …)
    /// or one of its sub-items (Drafts, Inventory, Segments, Payouts, …).
    /// Clears that section's last read error and "not a table" line so its
    /// panel can show the loading state instead of an old failure.
    func shopify(_ section: String) {
        shopifyTableErrors[section] = nil
        shopifyTableNone.remove(section)
        send("SHOPIFY \(section)")
    }
    func savePhoto(_ base64JPEG: String) { send("SAVE_PHOTO \(base64JPEG)") }
    func browserReload() { send("BROWSER RELOAD") }
    func ask(_ question: String) { send("ASK \(question)") }
    /// Peeky Code Doc: transport and Ask for the film on the Mac.
    func doc(_ action: String) { send("DOC \(action.replacingOccurrences(of: "\n", with: " "))") }
    func dictate(_ text: String) { send("DICTATE \(text)") }
    /// Streams in-progress speech so the Mac panel shows words as you talk.
    func partial(_ text: String) {
        send("PARTIAL \(text.replacingOccurrences(of: "\n", with: " "))")
    }
}

import Foundation
import Network

/// Local-network remote control for the assistant, used by the Peeky Remote
/// iOS app. Advertises a Bonjour service (_clicky._tcp) on the local network
/// and accepts newline-terminated text commands:
///
///   SHOW           – bring up the assistant panel
///   LISTEN         – show the panel in listening state (remote mic active)
///   LISTEN TALK    – same, on the Talk tab, streaming pause-delimited commands
///   STOP           – phone ended its recording with nothing to send; stop listening
///   COLLAPSE       – toggle: minimize the panel to its corner dot if it is
///                    showing, bring it back if it is minimized or hidden
///   MINIMIZE       – tuck the panel into its corner dot (same as the
///                    "Minimize to corner" button in the panel's header);
///                    no-op when it is already minimized or hidden
///   EXPAND         – bring the panel back out of the corner dot
///   STRIP          – toggle the panel's thin status-bar layout
///   TAB ASK        – switch the panel to the Ask tab
///   TAB DICTATE    – switch the panel to the Capture + Dictate tab
///                    (TAB CAPTURE / TAB CAPTURE_DICTATE are aliases)
///   TAB CODE       – switch the panel to Peeky Code
///   TAB TERMINAL   – switch the panel to Terminal
///   TAB EXTENSIONS – switch the panel to Extensions (TAB EXT is an alias)
///   TAB DOC        – switch the panel to Peeky Code Doc
///   VIDEO <action> – the video editor, which moved out to the separate
///                    ReelFlow app. Still parsed so older phone builds get a
///                    clean no-op; Peeky no longer answers with VIDEO_STATE.
///   DOC <action>   – Peeky Code Doc, the film playing in the tab: ASK (pause
///                    and show "Ask about <time>"; the phone then sends
///                    ASK <question> or DOC ASK_TEXT <question>), STOP_ASK,
///                    PLAYPAUSE, SKIP <±seconds>, SEEK <seconds>, RESTART,
///                    RESUME (after an answer), SUGGEST <i> (one of the
///                    suggested questions), SHOW_ME, DEEPER,
///                    READOUT ON|OFF (phone narrator audio; defaults off), STOP,
///                    PLAY_RECENT <i> (start the i-th recent film)
///   EXT <verb>[\t<key>=<value>\t…] – run an installed extension's action
///                    verb directly, with optional parameters; the Mac
///                    replies with EXT_STATUS OK|FAIL\t<message>
///   KEY ENTER      – press Return once in the currently focused Mac control
///   KEY PASTE      – press Command-V in the currently focused Mac control
///   BROWSER RELOAD – reload the active browser tab (like ⌘R)
///   SCREENSHOT CHROME – copy a full-resolution PNG of the whole display
///                    Chrome's front window is on to the Mac clipboard
///   CLAUDE PASTE   – put the image on the Mac clipboard (from CAPTURE or
///                    SCREENSHOT CHROME) into the Claude desktop app's chat
///                    box and send it; the Mac replies with CLAUDE_PASTE_STATUS
///   CLAUDE PASTE ONLY – the same, but leave the image in the chat box
///                    unsent so the user can type before sending
///   STACK ON       – start the local coding stack on the Mac for the chat
///                    in front (the shared Qwen model plus that project's
///                    servers)
///   STACK OFF      – stop the whole local coding stack
///   STACK STATUS   – ask for the stack's current state
///   TALK           – press the microphone button in the Claude desktop app;
///                    the reply is a CLAUDE_PASTE_STATUS line.
///   COPY AI CHAT   – press "Copy reply" under the newest AI reply in the
///                    NoCap Edit desktop app, leaving that reply on the Mac
///                    clipboard; the Mac replies with COPY_AI_CHAT_STATUS
///   GMAIL COMPOSE  – open a new Gmail compose window in the browser
///   GMAIL INBOX    – go back to the inbox list
///   GMAIL OPEN_LATEST – open the newest Primary-inbox email
///   GMAIL FOCUS_SUBJECT – click into the Subject field of the open compose window
///   GMAIL FOCUS_BODY – click into the message body of the open compose window
///   GMAIL SEND     – click Send on the open compose window
///   GMAIL REPLY    – click Reply on the open email (cursor lands in the body)
///   SPOTIFY <action> – control the Spotify desktop app: PLAYPAUSE, NEXT,
///                    PREVIOUS, VOLUME_UP, VOLUME_DOWN, MUTE, SHUFFLE, REPEAT,
///                    NOW_PLAYING, NEW_PLAYLIST (File → New Playlist),
///                    LIKE (⌥⇧B toggle), ADD_CURRENT <playlist name> (adds the
///                    playing track via Spotify's own context menu)
///   SPOTIFY ADD_TRACKS <playlist>\t<song>|<song>… – Web API: create the
///                    playlist if needed, search each song, append matches
///   YOUTUBE <action> – control the active YouTube tab in the browser:
///                    PLAYPAUSE, SKIP_FORWARD, SKIP_BACK, FULLSCREEN, MUTE,
///                    VOLUME_UP, VOLUME_DOWN, LIKE, SUBSCRIBE, COLLAPSE
///                    (toggles the browser window
///                    between minimized in the Dock and restored — the Mac
///                    replies with YOUTUBE_STATE so the phone's button label
///                    can flip between "Collapse" and "Expand"),
///                    OPEN (surface Safari's YouTube tab, even a pinned or
///                    minimized one, else open youtube.com in Safari),
///                    TOGGLE_APP (quit Safari, or open it again when it's
///                    already gone — what a double tap on the phone's Open
///                    tile sends, in both directions)
///   KEYNOTE <action> – a clicker for the Keynote slideshow on the Mac:
///                    OPEN (Keynote to the front, launching it if needed),
///                    PLAY (start from the current slide, or stop if playing),
///                    SELECT (start if stopped, else next build/slide),
///                    NEXT, PREV, FIRST, LAST, EXIT, BLACK, WHITE, POINTER,
///                    SWAP (presenter/audience displays), MOVIE (in a show,
///                    pause / play the movie on the current slide; outside
///                    one, start the show and leave the movie to the slide's
///                    own start setting), VIDEO_PLAY (from a standing start:
///                    first slide + start the show; in a show: pause / resume
///                    the movie), VIDEO_STOP (stop the show), VIDEO_PAUSE,
///                    VIDEO_RESTART, VIDEO_REWIND, VIDEO_FORWARD, VIDEO_END
///                    (Keynote's in-show movie keys K, I, J, L, O); the Mac
///                    replies with KEYNOTE_STATE after each one
///   CLASSREC <action> – the CLASS tab: START or STOP recording whatever the
///                    Mac's input hears (the class mic) to Desktop/Class
///                    Recordings; STATUS asks for the current state
///   GMAIL TRASH_OPEN – trash the email open in the browser (confirm on Mac)
///   WHATSAPP OPEN_CHAT <name> – open the named chat in the WhatsApp desktop app
///   WHATSAPP TYPE_TEXT <text> – tidy the text and type it into the open chat (does not send)
///   WHATSAPP TYPE_TEXT_IN <chat>\t<text> – open the chat first, then as TYPE_TEXT
///   WHATSAPP SEND             – press Return in the open chat's compose box (send what's typed)
///   WHATSAPP SEND_IN <chat>   – open the chat first, then as SEND
///   WHATSAPP PHOTO_IN <chat>\t<base64 JPEG> – open the chat, paste the photo into
///                    its compose box as an attachment (not sent; SEND sends it)
///   SHOPIFY <section> – point the Shopify admin tab already open in Chrome
///                    at one of the admin's sidebar sections (Home, Orders,
///                    Products, Customers, Growth, Discounts, Content, Markets,
///                    Finance, Analytics, Online Store, Apps, Settings) or any
///                    of their sidebar sub-items (Drafts, Inventory, Segments,
///                    Catalogs, Payouts, Live View, …). Every section also
///                    makes the Mac read that page's table (below).
///   SAVE_PHOTO <base64 JPEG> – write the photo to Desktop/VIRADETH_RESUME on the Mac,
///                    no app relay needed
///   DO <utterance> – universal voice command: Claude plans and executes it
///                    step by step in whatever app is frontmost (or that it
///                    opens), using only AXActions/AppDriver verbs
///   CONFIRM_OK <id> / CONFIRM_NO <id> – the phone's answer to a CONFIRM the
///                    Mac sent for an irreversible DO step
///   CHOOSE_OK <id>\t<index> / CHOOSE_NO <id> – the phone's answer to a CHOOSE
///   READ           – "what does it say?": Claude describes the frontmost
///                    window's content; the Mac replies with READ <text>
///
/// Lines the Mac sends to the phone:
///   STOP                      – recording was stopped from the Mac panel; send nothing
///   CLASSREC_STATE RECORDING\t<device> | IDLE\t<device>\t<last file> | FAIL\t<message>
///   CLASSREC_LEVEL <0-100>\t<elapsed seconds> – input level while recording
///   WHATSAPP_UNREAD <n>       – WhatsApp's unread badge changed (0 = cleared)
///   WHATSAPP_STATUS OK|FAIL\t<message> – outcome of the last WHATSAPP command
///   SHOPIFY_STATUS OK|FAIL\t<message> – outcome of the last SHOPIFY command
///   SHOPIFY_TABLE <base64 JSON> – a page's table read from Chrome:
///                    {"section":"Orders","headers":[…],
///                     "rows":[{"cells":[…],"href":"…"},…]}
///   SHOPIFY_TABLE_NONE <section> – that page opened in Chrome but has no
///                    table to mirror (a dashboard, cards or a chart)
///   SHOPIFY_TABLE_FAIL <section>\t<message> – that page could not be read
///   SAVE_PHOTO_STATUS OK|FAIL\t<message> – outcome of the last SAVE_PHOTO command
///   SCREENSHOT_STATUS OK|FAIL\t<message> – outcome of the last SCREENSHOT
///                    CHROME command; the phone shows it as a toast, unspoken
///   CLAUDE_PASTE_STATUS OK|FAIL\t<message> – outcome of the last CLAUDE PASTE
///                    command; the phone shows it as a toast, unspoken
///   STACK_STATE <ON|OFF|BUSY> <OK|FAIL>\t<project>\t<message> – the local
///                    coding stack: whether Qwen is running, the project it
///                    works for (empty for nobody), and a short toast line
///                    (empty when there is nothing to say)
///   STACK_STEP <DOING|DONE|FAIL>\t<label>\t<detail> – one step of a running
///                    STACK ON/OFF; a repeated label replaces its row; the
///                    phone draws them as a list under the key
///   STACK_FRONT\t<project> – the project of the chat in front in the Claude
///                    desktop app (display name, empty when that chat is not
///                    in a known project); sent on connect and whenever it
///                    changes
///   COPY_AI_CHAT_STATUS OK|FAIL\t<message> – outcome of the last COPY AI CHAT
///                    command; the phone shows it as a toast, unspoken
///   YOUTUBE_STATE COLLAPSED|EXPANDED – resulting state of the last
///                    YOUTUBE COLLAPSE toggle
///   KEYNOTE_STATE PLAYING|STOPPED – whether a slideshow is running after
///                    the last KEYNOTE command
///   GMAIL_UNREAD <n>          – Gmail's unread count changed (read from its
///                    tab title; 0 = cleared, or no Gmail tab open right now)
///   PEEKY_LAYOUT <state>       – HIDDEN, COLLAPSED, STRIP, or EXPANDED
///   CAPTURE        – start the ⌃⌥X drag-to-select region capture
///   ASK <question> – submit a question exactly as if typed in the panel
///   DICTATE <text> – treat text as finished dictation (clipboard, paired with
///                    the latest capture, + cleanup)
///   STATUS <text>  – progress of the in-flight DO command ("Opening Mail…")
///   STATUS_QUIET <text> – same, but the phone shows it without speaking
///   CONFIRM <id>\t<question>[\tSEND\t<recipient> | \tRUN\t<terminal>] – DO wants to run an
///                    irreversible step; answer with CONFIRM_OK <id> or
///                    CONFIRM_NO <id>. Newlines inside a field travel as
///                    U+2028 (the question may carry a "\n\n<preview>").
///                    The SEND form is a message about to go out: the phone
///                    shows a Cancel/Send card naming the recipient. RUN is
///                    a staged terminal line: Cancel/Run naming the terminal
///   CONFIRM_DONE <id>\tYES|NO – a CONFIRM was resolved (by the phone itself,
///                    or by someone answering it directly on the Mac's own
///                    panel) — clear that prompt if it's still showing
///   CHOOSE <id>\t<question>\t<opt>|<opt>… – DO needs one option picked
///                    (e.g. two contacts match a name); answer with
///                    CHOOSE_OK <id>\t<index> or CHOOSE_NO <id>
///   CHOOSE_DONE <id> – a CHOOSE was resolved or timed out; clear the prompt
///   READ <text>    – Claude's description of the frontmost window, for READ
///   DOC_STATE <title>\t<NONE|PLAYING|PAUSED>\t<pos>\t<dur>\t<chapter>\t<file:lines>\t<IDLE|LISTENING|THINKING|ANSWERED|FAILED>\t<q|q|q>
///                  – the film on Peeky Code Doc, sent on every change and once a second while playing
///   DOC_ANSWER <text> – Peeky's answer to a question about the paused frame (newlines as U+2028)
///   DOC_AUDIO <base64 M4A> – the same answer rendered with the film's narrator;
///                    sent only after the phone opts in with DOC READOUT ON
///   DOC_RECENT <title>|<title>… – films available to DOC PLAY_RECENT, newest first
@MainActor
final class RemoteControlService {
    var onShow: (() -> Void)?
    var onListen: (() -> Void)?
    var onListenTalk: (() -> Void)?
    /// Phone ended a recording with nothing to send; the Mac should stop too.
    var onStop: (() -> Void)?
    var onCollapse: (() -> Void)?
    var onMinimize: (() -> Void)?
    var onExpand: (() -> Void)?
    var onStrip: (() -> Void)?
    var onTab: ((String) -> Void)?
    var onEnter: (() -> Void)?
    var onPaste: (() -> Void)?
    var onGmail: ((String) -> Void)?
    var onSpotify: ((String) -> Void)?
    var onYouTube: ((String) -> Void)?
    var onKeynote: ((String) -> Void)?
    var onClassRec: ((String) -> Void)?
    var onWhatsApp: ((String) -> Void)?
    var onShopify: ((String) -> Void)?
    var onSavePhoto: ((Data) -> Void)?
    var onPeekyCapture: (() -> Void)?
    var onBrowserReload: (() -> Void)?
    var onCapture: (() -> Void)?
    /// `SCREENSHOT CHROME` — full-resolution PNG of the display Chrome's
    /// front window is on, onto the clipboard.
    var onScreenshotChrome: (() -> Void)?
    /// `CLAUDE PASTE` (send: true) / `CLAUDE PASTE ONLY` (send: false): paste the
    /// clipboard image into the Claude desktop app, and press Return only if `send`.
    var onClaudePaste: ((_ send: Bool) -> Void)?
    /// `STACK ON` / `STACK OFF` / `STACK STATUS` — the local coding stack.
    var onStack: ((String) -> Void)?
    /// `COPY AI CHAT`. Left nil, the service runs `NoCapEditCopy` itself and
    /// reports the result; tests set it to observe the command instead.
    var onCopyAIChat: (() -> Void)?
    var onAsk: ((String) -> Void)?
    var onDictate: ((String) -> Void)?
    var onPartial: ((String) -> Void)?
    var onDo: ((String) -> Void)?
    /// (id, confirmed) from CONFIRM_OK / CONFIRM_NO.
    var onConfirmResponse: ((String, Bool) -> Void)?
    var onChoiceResponse: ((String, Int?) -> Void)?
    var onRead: (() -> Void)?
    /// `EXT <verb>` — run an extension action with the parsed params.
    var onExtension: ((String, [String: String]) -> Void)?
    /// `DOC <action>` — Peeky Code Doc: ASK, ASK_TEXT <q>, STOP_ASK, PLAYPAUSE,
    /// SKIP <±s>, SEEK <s>, RESTART, RESUME, SUGGEST <i>, SHOW_ME, DEEPER,
    /// READOUT ON|OFF, STOP, PLAY_RECENT <i>.
    var onDocumentary: ((String) -> Void)?
    /// `VIDEO <action>` — the video editor, which moved out to ReelFlow.
    /// Kept so older phone builds get a clean no-op rather than an error.
    var onVideo: ((String) -> Void)?
    /// `SCREEN <n>`: put Peeky (panel and pointer) on display n, 1-based in
    /// the order macOS lists them — 1 is the built-in display when present.
    var onScreen: ((Int) -> Void)?
    /// Lines to send to a phone as soon as it connects (current state, e.g. unread counts).
    var greeting: (() -> [String])?

    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    func start() {
        do {
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let listener = try NWListener(using: params)
            listener.service = NWListener.Service(name: "MyClicky", type: "_clicky._tcp")
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            NSLog("RemoteControlService failed to start: \(error)")
        }
    }

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        connections[id] = connection
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                Task { @MainActor in self?.connections[id] = nil }
            } else if case .cancelled = state {
                Task { @MainActor in self?.connections[id] = nil }
            }
        }
        connection.start(queue: .main)
        receive(on: connection, buffer: Data())
        for line in greeting?() ?? [] {
            connection.send(content: Data((line + "\n").utf8), completion: .contentProcessed { _ in })
        }
    }

    /// The line the phone parses as "this page opened, but it isn't a table".
    static func shopifyTableNoneLine(for section: String) -> String {
        "SHOPIFY_TABLE_NONE \(section)"
    }

    private func reportQwenPaste(send: Bool) async {
        let result = await QwenChatPaste.run(send: send)
        broadcast(QwenChatPaste.statusLine(ok: result.ok, message: result.message))
        Task { @MainActor in
            ToastController.shared.show(result.message,
                                        icon: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                                        tint: result.ok ? .green : .red,
                                        duration: result.ok ? 2.4 : 3.5)
        }
    }

    private func reportCopyAIChat() async {
        let result = await NoCapEditCopy.run()
        broadcast(NoCapEditCopy.statusLine(ok: result.ok, message: result.message))
        Task { @MainActor in
            ToastController.shared.show(result.message,
                                        icon: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                                        tint: result.ok ? .green : .red,
                                        duration: result.ok ? 2.4 : 3.5)
        }
    }

    /// Sends a line to every connected phone (e.g. "STOP" to end recording).
    func broadcast(_ line: String) {
        let data = Data((line + "\n").utf8)
        for connection in connections.values {
            connection.send(content: data, completion: .contentProcessed { _ in })
        }
    }

    /// Buffers raw bytes (not decoded text) so a multi-byte character or a
    /// multi-megabyte line such as PHOTO_IN can arrive split across chunks.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self else { return }
                var buffer = buffer
                if let data {
                    buffer.append(data)
                    while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                        let lineData = buffer[buffer.startIndex..<newline]
                        buffer = Data(buffer[buffer.index(after: newline)...])
                        let line = String(decoding: lineData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !line.isEmpty { self.handle(line) }
                    }
                }
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receive(on: connection, buffer: buffer)
                }
            }
        }
    }

    /// `<verb>\tkey=value\tkey=value` → (verb, params). Values may hold
    /// spaces; keys are whatever the extension's manifest names them.
    static func parseExtensionCommand(_ rest: String) -> (String, [String: String]) {
        let fields = rest.split(separator: "\t", omittingEmptySubsequences: true).map { String($0) }
        guard let first = fields.first else { return ("", [:]) }
        let verb = first.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var params: [String: String] = [:]
        for field in fields.dropFirst() {
            guard let eq = field.firstIndex(of: "=") else { continue }
            let key = field[..<eq].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            params[key] = String(field[field.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (verb, params)
    }

    func handle(_ line: String) {
        if line == "SHOW" {
            onShow?()
        } else if line == "LISTEN" {
            onListen?()
        } else if line == "LISTEN TALK" {
            onListenTalk?()
        } else if line == "STOP" {
            onStop?()
        } else if line == "COLLAPSE" {
            onCollapse?()
        } else if line == "MINIMIZE" {
            onMinimize?()
        } else if line == "EXPAND" {
            onExpand?()
        } else if line == "STRIP" {
            onStrip?()
        } else if line == "CAPTURE" {
            onCapture?()
        } else if line == "SCREENSHOT CHROME" {
            onScreenshotChrome?()
        } else if line == "PEEKY_CAPTURE" {
            onPeekyCapture?()
        } else if line == "CLAUDE PASTE" {
            onClaudePaste?(true)
        } else if line == "CLAUDE PASTE ONLY" {
            onClaudePaste?(false)
        } else if line == "STACK ON" {
            onStack?("ON")
        } else if line == "STACK OFF" {
            onStack?("OFF")
        } else if line == "STACK STATUS" {
            onStack?("STATUS")
        } else if line == "COPY AI CHAT" {
            if let onCopyAIChat {
                onCopyAIChat()
            } else {
                Task { await reportCopyAIChat() }
            }
        } else if line == "QWEN PASTE" {
            Task { await reportQwenPaste(send: true) }
        } else if line == "QWEN PASTE ONLY" {
            Task { await reportQwenPaste(send: false) }
        } else if line == "QWEN SHOW" {
            Task { await QwenChatPaste.surfaceTab() }
        } else if line == "TALK" {
            Task { @MainActor [weak self] in
                let result = await ClaudeDesktopTalk.run()
                self?.broadcast("CLAUDE_PASTE_STATUS \(result.ok ? "OK" : "FAIL")\t" + result.message.replacingOccurrences(of: "\n", with: " "))
            }
        } else if line.hasPrefix("TAB ") {
            onTab?(String(line.dropFirst(4)))
        } else if line == "KEY ENTER" {
            onEnter?()
        } else if line == "KEY PASTE" {
            onPaste?()
        } else if line == "BROWSER RELOAD" {
            onBrowserReload?()
        } else if line.hasPrefix("GMAIL ") {
            onGmail?(String(line.dropFirst(6)))
        } else if line.hasPrefix("SPOTIFY ") {
            onSpotify?(String(line.dropFirst(8)))
        } else if line.hasPrefix("YOUTUBE ") {
            onYouTube?(String(line.dropFirst(8)))
        } else if line.hasPrefix("YTD ") {
            // The YouTube Desktop app (not the browser): passed on over its local socket; replies are YTD_STATE lines.
            YouTubeDesktopLink.shared.handle(String(line.dropFirst(4))) { [weak self] reply in self?.broadcast(reply) }
        } else if line.hasPrefix("KEYNOTE ") {
            onKeynote?(String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces))
        } else if line.hasPrefix("CLASSREC ") {
            onClassRec?(String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces))
        } else if line.hasPrefix("WHATSAPP ") {
            onWhatsApp?(String(line.dropFirst(9)))
        } else if line.hasPrefix("SHOPIFY ") {
            onShopify?(String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces))
        } else if line.hasPrefix("DOC ") {
            onDocumentary?(String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces))
        } else if line.hasPrefix("VIDEO ") {
            onVideo?(String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces))
        } else if line.hasPrefix("SAVE_PHOTO ") {
            if let data = Data(base64Encoded: String(line.dropFirst(11)).trimmingCharacters(in: .whitespaces)) {
                onSavePhoto?(data)
            }
        } else if line.hasPrefix("PARTIAL ") {
            onPartial?(String(line.dropFirst(8)))
        } else if line.hasPrefix("DICTATE ") {
            let text = String(line.dropFirst(8)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { onDictate?(text) }
        } else if line.hasPrefix("ASK ") {
            let question = String(line.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !question.isEmpty { onAsk?(question) }
        } else if line.hasPrefix("EXT ") {
            let (verb, params) = Self.parseExtensionCommand(String(line.dropFirst(4)))
            if !verb.isEmpty { onExtension?(verb, params) }
        } else if line.hasPrefix("DO ") {
            let utterance = String(line.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !utterance.isEmpty { onDo?(utterance) }
        } else if line.hasPrefix("CONFIRM_OK ") {
            onConfirmResponse?(String(line.dropFirst(11)).trimmingCharacters(in: .whitespaces), true)
        } else if line.hasPrefix("CONFIRM_NO ") {
            onConfirmResponse?(String(line.dropFirst(11)).trimmingCharacters(in: .whitespaces), false)
        } else if line.hasPrefix("CHOOSE_OK ") {
            // CHOOSE_OK <id>\t<index>
            let parts = String(line.dropFirst(10)).components(separatedBy: "\t")
            if parts.count == 2, let index = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                onChoiceResponse?(parts[0].trimmingCharacters(in: .whitespaces), index)
            }
        } else if line.hasPrefix("CHOOSE_NO ") {
            onChoiceResponse?(String(line.dropFirst(10)).trimmingCharacters(in: .whitespaces), nil)
        } else if line == "READ" {
            onRead?()
        } else if line.hasPrefix("SCREEN ") {
            if let n = Int(line.dropFirst(7).trimmingCharacters(in: .whitespaces)) { onScreen?(n) }
        }
    }
}

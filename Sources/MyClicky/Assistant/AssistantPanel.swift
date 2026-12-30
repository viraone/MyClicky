import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum AssistantStatus {
    case idle, listening, thinking, answering
}

/// What the panel is showing the user right now, one step finer than
/// `AssistantStatus`: listening splits into *speaking* and *paused*, because
/// the pause is where the user decides what happens next ("open Dino Dad's
/// conversation", or press STOP) and needs to be told they can.
enum AssistantPhase: Equatable {
    case ready, recording, paused, working, done

    /// Terminal palette — the same hues a shell prompt uses for its segments.
    var color: Color {
        switch self {
        case .ready: Color(red: 0.35, green: 0.78, blue: 0.98)     // cyan
        case .recording: Color(red: 1.0, green: 0.30, blue: 0.30)  // red
        case .paused: Color(red: 1.0, green: 0.68, blue: 0.20)     // amber
        case .working: Color(red: 0.72, green: 0.50, blue: 0.98)   // purple
        case .done: Color(red: 0.35, green: 0.85, blue: 0.45)      // green
        }
    }

    var label: String {
        switch self {
        case .ready: "ready"
        case .recording: "RECORDING"
        case .paused: "PAUSED"
        case .working: "working…"
        case .done: "DONE"
        }
    }

    var hint: String {
        switch self {
        case .ready: "press TALK, or click the mic"
        case .recording: "listening — keep talking"
        case .paused: "say a command (“open Dino Dad’s conversation”), or press STOP"
        case .working: "Peeky is on it"
        case .done: "finished — press TALK for the next one"
        }
    }

    var icon: String {
        switch self {
        case .ready: "chevron.right"
        case .recording: "record.circle.fill"
        case .paused: "pause.fill"
        case .working: "gearshape.2.fill"
        case .done: "checkmark.circle.fill"
        }
    }
}

/// The four card shapes. `half` is a narrow column — half the tall card's
/// width at its full height — for parking Peeky down one side of the
/// screen next to what's being worked on. Tabs go icon-only to fit. `full`
/// is the normal width run the whole height of the screen, for reading
/// code and a long answer at once.
enum PanelSize: Int, CaseIterable, Comparable {
    case half, normal, tall, full
    static func < (a: PanelSize, b: PanelSize) -> Bool { a.rawValue < b.rawValue }
    var symbol: String {
        switch self {
        case .half: return "rectangle.lefthalf.inset.filled"
        case .normal: return "rectangle.inset.filled"
        case .tall: return "rectangle.portrait.inset.filled"
        case .full: return "arrow.up.left.and.arrow.down.right.square"
        }
    }
    var label: String {
        switch self {
        case .half: return "Half width — a tall column down one side"
        case .normal: return "Normal"
        case .tall: return "Tall — room for a long answer"
        case .full: return "Full screen — edge to edge"
        }
    }
}

enum AssistantTab: String, CaseIterable {
    /// Listed first so it's the leftmost tab: asking is what the panel is
    /// for most of the time.
    case ask = "Peeky Agent"
    /// Region captures and dictation share one tab; both land on the clipboard together.
    case captureDictate = "Peeky Capture"
    /// Voice/typed commands Peeky *acts on* (e.g. "create a calendar event
    /// at 2pm"), same plan-and-do flow as the phone's TALK button.
    case talk = "Peeky Actions"
    /// A dropped project folder Claude can answer questions about. The
    /// project text is prompt-cached, so follow-ups cost a fraction of the
    /// first question.
    case code = "Peeky Code"
    /// A real shell, started in the Peeky Code project's folder. Local
    /// only — never talks to Claude.
    case terminal = "Terminal"
    /// Describe a picture → Z-Image Turbo draws it right here on this Mac.
    /// Free and local: the description never leaves the machine.
    case createImage = "create_image"
    /// The Flyer Maker: pick comic photos, type their names and the show
    /// details, and save the 1080x1350 poster as a PNG.
    case flyerMaker = "Flyer Maker"
    /// Pick a code file → Claude writes a documentary script → Manim +
    /// Kokoro render a narrated film locally. Only the script step is paid.
    case documentary = "Peeky Code Doc"
    /// Installed extensions (languages, themes, formatters, linters,
    /// actions) and the marketplace to get more.
    case extensions = "Extensions"

    var icon: String {
        switch self {
        case .ask: "bubble.left.and.text.bubble.right"
        case .captureDictate: "camera.on.rectangle"
        case .talk: "bolt.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .terminal: "terminal"
        case .createImage: "photo.badge.plus"
        case .flyerMaker: "photo.artframe"
        case .documentary: "film.stack"
        case .extensions: "puzzlepiece.extension"
        }

    }

    /// Tabs with a mic: everything but the terminal, extensions and Flyer Maker.
    var takesVoice: Bool { self != .terminal && self != .extensions && self != .flyerMaker }

    /// One-word name for the half-width column's tab bar.
    var shortName: String {
        switch self {
        case .ask: "Agent"
        case .captureDictate: "Capture"
        case .talk: "Talk"
        case .code: "Code"
        case .terminal: "Term"
        case .createImage: "Image"
        case .flyerMaker: "Flyer"
        case .documentary: "Doc"
        case .extensions: "Ext"
        }
    }

    /// Restores a tab from its persisted raw value. Older builds saved the
    /// Ask tab as "Peeky Ask"; it is the same tab as "Peeky Agent" today.
    static func fromStoredRawValue(_ raw: String) -> AssistantTab? {
        if raw == "Peeky Ask" { return .ask }
        return AssistantTab(rawValue: raw)
    }
}

enum CodeAIProvider: String, CaseIterable {
    case claude
    case deepseek

    var label: String {
        switch self {
        case .claude: return "Claude"
        case .deepseek: return "DeepSeek"
        }
    }
}

/// One line of the Peeky Code tab's conversation.
struct CodeLogEntry: Identifiable, Equatable {
    enum Kind { case question, answer, status, error }
    let id = UUID()
    let time = Date()
    let kind: Kind
    let text: String
}

/// One line of the Talk tab's terminal-style log.
struct TalkLogEntry: Identifiable, Equatable {
    /// `copied` carries the passage a copy verb put on the clipboard.
    enum Kind { case command, status, error, copied }
    let id = UUID()
    let time = Date()
    let kind: Kind
    let text: String
}

/// Which corner (or edge) of the panel is being dragged to resize it.
enum PanelResizeCorner: Equatable {
    case topLeading, topTrailing, bottomLeading, bottomTrailing
    /// The whole bottom edge: drag it up to shrink the panel, down to grow
    /// it. Only the height changes; the top edge stays put.
    case bottom
    /// The top edge changes height without moving the bottom edge.
    case top
    /// The whole left edge: drag it out to widen the panel, in to narrow
    /// it. Only the width changes; the right edge stays put.
    case leading

    var isEdge: Bool { self == .bottom || self == .top || self == .leading }

    /// The opposite corner, which stays put while this one moves.
    func anchor(in rect: NSRect) -> NSPoint {
        switch self {
        case .topLeading: NSPoint(x: rect.maxX, y: rect.minY)
        case .topTrailing, .top: NSPoint(x: rect.minX, y: rect.minY)
        case .bottomLeading, .leading: NSPoint(x: rect.maxX, y: rect.maxY)
        case .bottomTrailing, .bottom: NSPoint(x: rect.minX, y: rect.maxY)
        }
    }

    /// This corner's own point.
    func point(in rect: NSRect) -> NSPoint {
        switch self {
        case .topLeading: NSPoint(x: rect.minX, y: rect.maxY)
        case .topTrailing, .top: NSPoint(x: rect.maxX, y: rect.maxY)
        case .bottomLeading, .leading: NSPoint(x: rect.minX, y: rect.minY)
        case .bottomTrailing, .bottom: NSPoint(x: rect.maxX, y: rect.minY)
        }
    }

    /// The top edge must stop at the screen boundary instead of shifting its bottom anchor.
    func resizedFrame(from start: NSRect, dragged: NSPoint, minimum: NSSize,
                      maximum: NSSize, visible: NSRect) -> NSRect {
        if self == .top {
            let limit = max(0, min(maximum.height, visible.maxY - start.minY))
            let height = min(max(dragged.y - start.minY, min(minimum.height, limit)), limit)
            return NSRect(x: start.minX, y: start.minY, width: start.width, height: height)
        }
        let anchor = anchor(in: start)
        let width = min(max(abs(dragged.x - anchor.x), minimum.width), maximum.width)
        let height = min(max(abs(dragged.y - anchor.y), minimum.height), maximum.height)
        let x = self == .leading || dragged.x < anchor.x ? anchor.x - width : anchor.x
        let y = isEdge || dragged.y < anchor.y ? anchor.y - height : anchor.y
        return NSRect(x: min(max(x, visible.minX), visible.maxX - width),
                      y: min(max(y, visible.minY), visible.maxY - height), width: width, height: height)
    }

}

/// Which version of a screen capture — as originally grabbed, or after the
/// user edited it in an external app like Preview — rides on the clipboard.
enum CaptureClipboardChoice { case original, edited }

/// The ✕ on one thumbnail of the Original/Edited pair. A dedicated view
/// (rather than a plain button) so it can brighten on hover.
struct CaptureVersionCloseButton: View {
    let which: CaptureClipboardChoice
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.black.opacity(hovering ? 0.75 : 0.55)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(6)
        .help(which == .original
              ? "Drop the original — keep the edited version"
              : "Drop the edited version — back to the original")
        .onHover { hovering = $0 }
    }
}

/// Copy button that copies the image to the clipboard when clicked.
struct CopyButton: View {
    let image: NSImage
    @State private var hovering = false

    var body: some View {
        Button(action: copyToClipboard) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovering ? .cyan : .white.opacity(0.6))
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.cyan.opacity(hovering ? 0.3 : 0.2)))
                .overlay(Circle().strokeBorder(Color.cyan.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help("Copy image to clipboard")
        .onHover { hovering = $0 }
    }

    private func copyToClipboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }
}

/// One small thumbnail in the Capture tab's tray strip: the picture (its
/// edited version if there is one), a cyan ring when it's the one in the
/// big preview, and its own ✕ that appears on hover.
struct CaptureTrayThumb: View {
    let item: AssistantState.CaptureTrayItem
    let isSelected: Bool
    let onSelect: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        Image(nsImage: item.edited ?? item.image)
            .resizable()
            .aspectRatio(contentMode: item.kind == .file ? .fit : .fill)
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isSelected ? Color.cyan.opacity(0.85) : Color.white.opacity(0.2),
                              lineWidth: isSelected ? 2 : 1))
            .opacity(isSelected || hovering ? 1 : 0.7)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
            .overlay(alignment: .topTrailing) {
                if hovering || isSelected {
                    Button(action: onRemove) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 14, height: 14)
                            .background(Circle().fill(Color.black.opacity(0.7)))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(3)
                    .help("Remove \(item.url.lastPathComponent) from the tray")
                }
            }
            .help(item.url.lastPathComponent)
            .onHover { hovering = $0 }
    }
}

/// A file name that turns into a text field on double-click so the file can
/// be renamed in place, Finder-style. Only the base name is editable; the
/// extension sits beside the field and stays put. Return commits, Escape
/// cancels, and clicking elsewhere commits too. `onRename` gets the full new
/// name and says whether the rename took; either way the field closes (a
/// failure is reported through the panel's error line).
struct RenamableFileName: View {
    let fileName: String
    let font: Font
    let color: Color
    let onRename: (String) -> Bool
    /// The base name being typed; nil while the plain label is showing.
    @State private var draft: String?
    @FocusState private var focused: Bool

    private var baseName: String { (fileName as NSString).deletingPathExtension }
    private var pathExtension: String { (fileName as NSString).pathExtension }

    var body: some View {
        if draft != nil {
            // Deliberately bigger and brighter than the label it replaces:
            // the small dim name is easy to lose once it turns into a field.
            HStack(spacing: 2) {
                TextField("", text: Binding(get: { draft ?? "" }, set: { draft = $0 }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(minWidth: 220, maxWidth: 320)
                    .focused($focused)
                    .onSubmit(commit)
                    .onExitCommand(perform: cancel)
                    .onChange(of: focused) { isFocused in
                        if !isFocused { commit() }
                    }
                if !pathExtension.isEmpty {
                    Text(".\(pathExtension)")
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.cyan.opacity(0.95), lineWidth: 2))
            .shadow(color: .cyan.opacity(0.35), radius: 6)
            .onAppear {
                // Focus after the field has landed in the hierarchy; setting
                // it in the same pass as the swap is silently dropped.
                DispatchQueue.main.async { focused = true }
            }
        } else {
            Text(fileName)
                .font(font)
                .foregroundStyle(color)
                .lineLimit(1)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { draft = baseName }
                .help("Double-click to rename the file")
        }
    }

    private func commit() {
        guard let typed = draft else { return }
        draft = nil
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != baseName else { return }
        _ = onRename(Self.fullName(base: trimmed, extension: pathExtension))
    }

    private func cancel() {
        draft = nil
    }

    /// Re-attaches the extension unless the user typed it themselves.
    static func fullName(base: String, extension ext: String) -> String {
        guard !ext.isEmpty else { return base }
        if base.lowercased().hasSuffix(".\(ext.lowercased())") { return base }
        return "\(base).\(ext)"
    }
}

@MainActor
final class AssistantState: ObservableObject {
    @Published var status: AssistantStatus = .idle {
        didSet {
            guard status != oldValue else { return }
            // A fresh recording starts hot; anything else clears the pause
            // machinery so a stale timer can't flip a later state.
            speechIdleTask?.cancel()
            speechActive = status == .listening
            updateMicLive()
        }
    }
    @Published var transcript = "" {
        didSet {
            // Words arriving means the user is speaking. Neither the phone nor
            // the Mac recogniser reports a pause, so it's inferred: partials
            // stop coming, the panel turns amber a moment later.
            if status == .listening, transcript != oldValue { noteSpeech() }
        }
    }
    /// True while partial transcripts are still arriving. Drives the
    /// recording/paused split that the user relies on to time a command.
    @Published private(set) var speechActive = false
    private var speechIdleTask: Task<Void, Never>?
    /// How long without new words before "speaking" becomes "paused". iOS
    /// finalises a segment after roughly this much silence, so it also lines
    /// up with when a spoken command would actually be committed.
    private static let pauseAfter: UInt64 = 1_400_000_000

    private func noteSpeech() {
        speechActive = true
        speechIdleTask?.cancel()
        speechIdleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.pauseAfter)
            guard !Task.isCancelled, let self, self.status == .listening else { return }
            self.speechActive = false
            self.onPause?()
        }
    }

    /// Fires when speech has stopped for `pauseAfter` while listening — the
    /// Talk tab runs whatever was said since the last pause.
    var onPause: (() -> Void)?
    /// A Talk recording is still open after a command ran: the panel stays
    /// green until the next words arrive.
    @Published var chaining = false
    /// A phone-driven recording is open (TALK or ASK stream), whatever the
    /// panel's own status is showing. Mirrors the controller's flag.
    @Published var streaming = false {
        didSet { if streaming != oldValue { updateMicLive() } }
    }
    /// The mic is hot — locally or on the phone — and words are being
    /// captured right now. This is what the red REC badge follows; it is
    /// deliberately independent of `phase`, because a green "Done" with the
    /// stream still open is exactly the moment it must not go quiet.
    var micLive: Bool { status == .listening || streaming }
    /// When the current hot-mic stretch began, for the elapsed readout.
    @Published var micLiveSince: Date?
    private func updateMicLive() {
        if micLive {
            if micLiveSince == nil { micLiveSince = Date() }
        } else {
            micLiveSince = nil
        }
    }
    /// Talk tab log: every command spoken and every line Peeky reported
    /// back, timestamped. ⌘K clears it like a terminal.
    @Published var talkLog: [TalkLogEntry] = []

    func logTalk(_ kind: TalkLogEntry.Kind, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // The planner re-posts the same status while it works; one line each.
        if let last = talkLog.last, last.kind == kind, last.text == trimmed { return }
        talkLog.append(TalkLogEntry(kind: kind, text: trimmed))
        if talkLog.count > 400 { talkLog.removeFirst(talkLog.count - 400) }
    }

    func clearTalkLog() {
        talkLog = []
        answer = ""
        errorText = nil
        copiedPreview = nil
    }

    // MARK: Peeky Code

    /// The project dropped on the Code tab, nil until one is.
    @Published var codeProject: CodeProject? {
        didSet {
            codeXcodeContainer = codeProject.flatMap { XcodeRunner.container(in: $0.root) }
            invalidateCodeAnswerCaches()
        }
    }
    /// Git, GitHub CLI, branch, issue, and pull-request state for that project.
    let github = GitHubIntegrationModel()
    /// Installed extensions and the remote catalog. Owned here so the
    /// Extensions tab and the Code tab's Format/Lint buttons share one
    /// registry; the controller wires the planner and the remote to it.
    let extensions = ExtensionManager()
    let marketplace = ExtensionMarketplace()
    /// Bumped whenever the code theme or an extension grammar changes so
    /// the open file re-paints.
    @Published var codeThemeGeneration = 0
    /// Findings from extension linters, by file path — drawn like LSP
    /// diagnostics but kept apart so a re-lint replaces only its own.
    @Published var codeLintFindings: [String: [ExtensionScriptRunner.LintFinding]] = [:]
    /// What the last Format/Lint did, for the file header ("Prettier: 3 lines changed").
    @Published var codeToolStatus: String?
    /// True while a formatter or linter is running on the focused file.
    @Published var codeToolBusy = false
    /// True while a dropped folder is being read off disk.
    @Published var codeLoading = false
    /// Questions and answers about the project, oldest first.
    @Published var codeLog: [CodeLogEntry] = []
    /// What the last question cost — shown so the cache saving is visible.
    @Published var codeUsage: AnthropicService.Usage?
    /// The project card is expanded into its file list.
    @Published var codeShowingFiles = false
    /// Browsing must not discard the active editor's draft or language-server state.
    func showCodeFiles() {
        guard codeProject != nil else { return }
        codeShowingFiles = true
    }

    func toggleCodeFiles() {
        if codeShowingFiles { codeShowingFiles = false }
        else { showCodeFiles() }
    }

    /// Path of the file open in the preview, retained while browsing the project.
    @Published var codeFocusedFile: String? {
        didSet {
            // Returning from the browser to the same file keeps its live edit.
            guard codeFocusedFile != oldValue else { return }
            codeLSPHover = nil
            codeLSPDiagnosticPreview = nil
            // A freshly opened file is there to be read; the caret only
            // folds the one you're on.
            if codeFocusedFile != nil, codeFocusedFile != oldValue { codeViewerCollapsed = false; codeViewerExpanded = false; closeCodeFind() }
            codeDraft = codeFocusedFile.flatMap { codeCurrentText(of: $0) } ?? ""
            if let path = codeFocusedFile { onLSPFocusFile?(path, codeDraft) }
            invalidateCodeAnswerCaches()
        }
    }
    /// Files Peeky has saved since the project was read, by path. The
    /// project snapshot (and so the cached block Claude sees) stays as
    /// loaded; these ride along with a question as a small addendum, which
    /// costs pennies where re-bundling would be a full-price cache write.
    @Published var codeEdits: [String: String] = [:] {
        didSet { invalidateCodeAnswerCaches() }
    }
    /// The focused file's text as it stands in the editor.
    @Published var codeDraft = "" {
        didSet {
            if let path = codeFocusedFile { onLSPDocumentChange?(path, codeDraft) }
            guard let path = codeFocusedFile, codeDraft != codeCurrentText(of: path) else {
                codeSaveTask?.cancel(); return
            }
            // Autosave a beat after typing stops.
            codeSaveTask?.cancel()
            codeSaveTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled, self.codeFocusedFile == path else { return }
                self.onSaveCodeFile?(path, self.codeDraft)
            }
        }
    }
    private var codeSaveTask: Task<Void, Never>?
    /// When the focused file was last written to disk, for the header.
    @Published var codeLastSaved: Date?
    static let defaultCodeFontSize: CGFloat = 12.5
    @Published var codeFontSize = defaultCodeFontSize
    @Published var codeLSPStatus: CodeLSPStatus = .inactive
    /// Off keeps the project loaded for Q&A but sheds the language server
    /// and its node workers (≈300 MB). Remembered across launches.
    @Published var codeLSPEnabled = UserDefaults.standard.object(forKey: "codeLSPEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(codeLSPEnabled, forKey: "codeLSPEnabled") }
    }
    @Published var codeLSPDiagnostics: [String: [CodeLSPDiagnostic]] = [:]
    @Published var codeLSPHover: String?
    @Published var codeLSPDiagnosticPreview: String?
    @Published var codeLSPCaretOffset = 0

    func zoomCode(by steps: Int) {
        if steps == 0 {
            codeFontSize = Self.defaultCodeFontSize
        } else {
            codeFontSize = min(28, max(9, codeFontSize + CGFloat(steps)))
        }
    }

    /// Folders in the file list the user has folded shut. Reset on load.
    @Published var codeCollapsedFolders: Set<String> = []

    // MARK: Run in Simulator
    /// The Xcode project/workspace inside the loaded folder, if any — shows
    /// ▶ Run. Looked up once per project load, not on every re-render.
    private(set) var codeXcodeContainer: URL?
    @Published var codeRunPhase: XcodeRunner.Phase = .idle
    @Published var codeBuildErrors: [XcodeRunner.BuildError] = []
    /// Set by an error row; the editor scrolls there once the file is open.
    @Published var codeJumpToLine: Int?
    @Published var codeJumpLineCount = 1
    /// Text the bottom question box should adopt (an error row filled it in).
    @Published var codePrefillQuestion: String?
    var onRunCode: (() -> Void)?
    var onCancelRun: (() -> Void)?
    var codeRunning: Bool {
        switch codeRunPhase { case .building, .installing: return true; default: return false }
    }

    // MARK: Code find bar
    @Published var codeFindVisible = false
    @Published var codeFindQuery = "" { didSet { if codeFindQuery != oldValue { codeFindIndex = 0 } } }
    /// Which match is current, 0-based into `codeFindMatches`.
    @Published var codeFindIndex = 0
    /// Bumped to ask the find field to take keyboard focus.
    @Published var codeFindFocusRequest = 0

    /// Every place the query appears in the draft (case-insensitive).
    var codeFindMatches: [NSRange] {
        guard codeFindVisible, !codeFindQuery.isEmpty else { return [] }
        let text = codeDraft as NSString
        var out: [NSRange] = []
        var from = 0
        while from < text.length {
            let r = text.range(of: codeFindQuery, options: [.caseInsensitive], range: NSRange(location: from, length: text.length - from))
            if r.location == NSNotFound { break }
            out.append(r)
            from = r.location + max(r.length, 1)
        }
        return out
    }
    func codeFindStep(_ delta: Int) {
        let count = codeFindMatches.count
        guard count > 0 else { return }
        codeFindIndex = ((codeFindIndex + delta) % count + count) % count
    }
    func closeCodeFind() {
        codeFindVisible = false
        codeFindQuery = ""
    }

    // MARK: Terminal
    /// The shell behind the Terminal tab. Lives as long as the panel does,
    /// so switching tabs doesn't lose your session.
    let terminal = TerminalSession()
    let documentary = CodeDocumentaryModel()
    let createImage = CreateImageModel()
    let flyerMaker = FlyerMakerModel()
    var onRestartTerminal: (() -> Void)?

    /// The file as it currently is on disk (after any Peeky saves).
    func codeCurrentText(of path: String) -> String? {
        codeEdits[path] ?? codeProject?.file(at: path)?.text
    }
    var codeDraftDirty: Bool {
        guard let path = codeFocusedFile, let current = codeCurrentText(of: path) else { return false }
        return codeDraft != current
    }
    /// An answer's code block that's just quoting `path` as it is.
    func codeBlockIsAlreadyInFile(_ code: String, path: String) -> Bool {
        guard let text = codeLiveText(of: path) else { return false }
        return CodeBlockApplier.alreadyContains(code, in: text)
    }
    /// Current text of a file: the unsaved draft when it's the open one.
    func codeLiveText(of path: String) -> String? {
        path == codeFocusedFile ? codeDraft : codeCurrentText(of: path)
    }
    var codePaths: [String] { codeProject?.files.map(\.path) ?? [] }

    /// Working out where an answer's code blocks and backticked names point
    /// means regex-scanning every file in the project. The answer log
    /// re-renders on many state changes, and redoing those scans each time
    /// was a visible stutter on every keystroke in the question box. The
    /// results only move when the project, the focused file or the saved
    /// edits change, so they are kept until then.
    private var codeLinkedProseCache: [String: AttributedString] = [:]
    private var codeLocateCache: [String: CodeBlockLocator.Location?] = [:]
    private func invalidateCodeAnswerCaches() {
        codeLinkedProseCache.removeAll()
        codeLocateCache.removeAll()
    }

    /// Where a code block from an answer belongs — free, from the bundle.
    func codeLocate(code: String, find: String?, tagged: String?) -> CodeBlockLocator.Location? {
        guard codeProject != nil else { return nil }
        let key = code + "\u{0}" + (find ?? "") + "\u{0}" + (tagged ?? "")
        if let cached = codeLocateCache[key] { return cached }
        let location = CodeBlockLocator.locate(code: code, find: find, tagged: tagged, focused: codeFocusedFile,
                                               paths: codePaths, text: { self.codeLiveText(of: $0) })
        codeLocateCache[key] = location
        return location
    }

    /// Opens the file and puts the caret on the line.
    func jump(to location: CodeBlockLocator.Location) {
        if codeFocusedFile != location.path { codeFocusedFile = location.path }
        codeShowingFiles = false
        if let line = location.line {
            codeJumpToLine = line
            codeJumpLineCount = max(1, location.lineCount)
        }
    }

    /// Prose with `identifiers` that exist in the project turned into links.
    func codeLinkedProse(_ prose: String) -> AttributedString {
        guard codeProject != nil else { return AttributedString(prose) }
        if let cached = codeLinkedProseCache[prose] { return cached }
        var out = AttributedString(prose)
        let ns = prose as NSString
        let regex = Self.backtickedNameRegex
        for m in regex.matches(in: prose, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: m.range(at: 1))
            let loc: CodeBlockLocator.Location?
            if let path = CodeBlockLocator.resolve(name, in: codePaths), name.contains(".") {
                loc = CodeBlockLocator.Location(path: path, line: nil, lineCount: 0)
            } else {
                loc = CodeBlockLocator.locate(identifier: name, focused: codeFocusedFile, paths: codePaths, text: { self.codeLiveText(of: $0) })
            }
            guard let loc, let range = Range(m.range, in: prose),
                  let lower = AttributedString.Index(range.lowerBound, within: out),
                  let upper = AttributedString.Index(range.upperBound, within: out) else { continue }
            out[lower..<upper].link = Self.jumpURL(for: loc)
            out[lower..<upper].underlineStyle = .single
            out[lower..<upper].foregroundColor = NSColor(AssistantPhase.working.color)
        }
        codeLinkedProseCache[prose] = out
        return out
    }
    private static let backtickedNameRegex = try! NSRegularExpression(pattern: "`([^`\\n]{3,80})`")

    static func jumpURL(for loc: CodeBlockLocator.Location) -> URL {
        var c = URLComponents()
        c.scheme = "peeky-code"; c.host = "jump"
        c.queryItems = [URLQueryItem(name: "path", value: loc.path), URLQueryItem(name: "line", value: loc.line.map(String.init))]
        return c.url!
    }
    static func jumpLocation(from url: URL) -> CodeBlockLocator.Location? {
        guard url.scheme == "peeky-code", let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let path = items.first(where: { $0.name == "path" })?.value else { return nil }
        let line = items.first(where: { $0.name == "line" })?.value.flatMap(Int.init)
        return CodeBlockLocator.Location(path: path, line: line, lineCount: 1)
    }
    /// Edited files whose text differs from the snapshot Claude has cached.
    var codeChangedFiles: [(path: String, text: String)] {
        codeEdits.compactMap { path, text in
            guard let original = codeProject?.file(at: path)?.text, original != text else { return nil }
            return (path, text)
        }.sorted { $0.path < $1.path }
    }
    /// The file preview is folded down to its header row.
    @Published var codeViewerCollapsed = false {
        didSet { if codeViewerCollapsed { codeViewerExpanded = false } }
    }
    /// The file preview fills the tab (log hidden) instead of the usual split.
    @Published var codeViewerExpanded = false
    /// Pictures (screenshots, mockups, error dialogs) that ride along with
    /// every code question until removed. Listed by name only.
    @Published var codeImages: [AskAttachment] = []
    static let maxCodeImages = 5
    /// Pictures ride along with every code question; the Claude service
    /// sends them.
    var codeAcceptsImages: Bool { true }
    /// Estimated dollars spent on code questions since install, from the
    /// token counts each answer reports. Persisted so it survives relaunch.
    @Published var codeSpentUSD: Double = UserDefaults.standard.double(forKey: codeSpentKey) {
        didSet { UserDefaults.standard.set(codeSpentUSD, forKey: Self.codeSpentKey) }
    }
    static let codeSpentKey = "peeky.code.spentUSD"
    /// Real month-to-date spend from the Admin API, nil without an admin key
    /// or before the first fetch. When present it replaces the estimate.
    @Published var codeLiveCost: AnthropicService.LiveCost?
    static let codeProviderKey = "peeky.code.provider"
    @Published var codeAIProvider = CodeAIProvider(
        rawValue: UserDefaults.standard.string(forKey: codeProviderKey) ?? ""
    ) ?? .claude {
        didSet {
            UserDefaults.standard.set(codeAIProvider.rawValue, forKey: Self.codeProviderKey)
        }
    }

    func logCode(_ kind: CodeLogEntry.Kind, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        codeLog.append(CodeLogEntry(kind: kind, text: trimmed))
    }

    /// The Q&A pairs sent back with the next question so it can build on
    /// them. Status and error lines aren't part of the conversation.
    var codeHistory: [(question: String, answer: String)] {
        var pairs: [(String, String)] = []
        var pendingQuestion: String?
        for entry in codeLog {
            switch entry.kind {
            case .question: pendingQuestion = entry.text
            case .answer:
                if let q = pendingQuestion { pairs.append((q, entry.text)); pendingQuestion = nil }
            case .status, .error: continue
            }
        }
        return pairs
    }

    func clearCodeLog() {
        codeLog = []
        codeUsage = nil
        errorText = nil
    }

    /// Back to listening after a segment ran mid-recording, already in the
    /// paused (amber) state rather than flashing "recording".
    func resumeListeningPaused() {
        status = .listening
        speechIdleTask?.cancel()
        speechActive = false
    }

    /// The single thing the panel colours itself by.
    var phase: AssistantPhase {
        switch status {
        case .idle: .ready
        case .listening: speechActive || transcript.isEmpty ? .recording : .paused
        case .thinking: .working
        case .answering: .done
        }
    }
    var accent: Color { phase.color }
    @Published var answer = ""
    /// One row per browser-agent tool call, live while the Agent runs.
    @Published var agentSteps: [AgentStep] = []
    /// A passage copied off the screen by voice. Deliberately NOT `answer`:
    /// the planner writes a running commentary there and finishes every plan
    /// with "Done.", which would wipe the text the moment it appeared. This
    /// sits underneath and survives, monospaced, because indentation in code
    /// is meaning rather than decoration.
    @Published var copiedPreview: String?
    @Published var errorText: String?
    @Published var collapsed = false
    /// Shrunk in place to a thin bar — mic, phase, nothing else. Distinct
    /// from `collapsed`, which tucks a dot into the screen corner.
    @Published var strip = false
    /// The strip folded to half its width — phase icon, mic, chevron, no
    /// label. The strip's leading icon toggles it; kept across strip visits.
    @Published var stripFolded = false
    /// A hidden tab can't become the current one: when the app tries to
    /// switch there (TALK lands on Actions, a capture on Capture…) the panel
    /// stays put, so hidden really means gone from view.
    @Published var tab: AssistantTab = .ask {
        didSet {
            if hiddenTabs.contains(tab) {
                tab = hiddenTabs.contains(oldValue) ? (visibleTabs.first ?? oldValue) : oldValue
                return
            }
            if oldValue == .captureDictate && tab != .captureDictate {
                captureEditing = false
            }
        }
    }
    var shouldLowerForBackgroundClick: Bool { !collapsed }
    /// Tabs the user has switched off in the gear menu. They drop out of the
    /// tab bar; everything else about them stays put so turning one back on
    /// is instant. Persisted so the choice sticks between launches.
    @Published var hiddenTabs: Set<AssistantTab> = AssistantState.loadHiddenTabs() {
        didSet {
            UserDefaults.standard.set(hiddenTabs.map(\.rawValue).sorted(), forKey: AssistantState.hiddenTabsKey)
            if hiddenTabs.contains(tab), let fallback = visibleTabs.first { tab = fallback }
        }
    }
    static let hiddenTabsKey = "assistantHiddenTabs"
    /// The tabs the bar shows, in their usual order. Never empty: the last
    /// visible tab can't be hidden, so there's always somewhere to land.
    var visibleTabs: [AssistantTab] { AssistantTab.allCases.filter { !hiddenTabs.contains($0) } }
    func isTabVisible(_ tab: AssistantTab) -> Bool { !hiddenTabs.contains(tab) }
    /// Whether the gear menu lets this tab be switched off — false only for
    /// the sole remaining visible tab.
    func canHideTab(_ tab: AssistantTab) -> Bool { hiddenTabs.contains(tab) || visibleTabs.count > 1 }
    func setTab(_ tab: AssistantTab, visible: Bool) {
        if visible { hiddenTabs.remove(tab) }
        else if canHideTab(tab) { hiddenTabs.insert(tab) }
    }
    static func loadHiddenTabs(defaults: UserDefaults = .standard) -> Set<AssistantTab> {
        let raw = defaults.stringArray(forKey: hiddenTabsKey) ?? []
        var hidden = Set(raw.compactMap { AssistantTab.fromStoredRawValue($0) })
        // A stale or hand-edited default must never leave the bar empty.
        if hidden.count >= AssistantTab.allCases.count { hidden.remove(.ask) }
        return hidden
    }
    /// Last dictation result (on the clipboard, paired with the capture if any).
    @Published var dictationText = ""
    /// Last region capture (saved to disk; on the clipboard, paired with the dictation if any).
    @Published var captureImage: NSImage? {
        // A new or re-picked screenshot comes to the front, over Design.
        didSet {
            guard captureImage != nil, designing else { return }
            designing = false
            designPaused = true
        }
    }
    /// The Capture tab is showing the Design editor instead of the screenshot.
    @Published var designing = false {
        didSet { if designing { designPaused = false } }
    }
    /// A screenshot or another tab covered Design; it was not left on purpose. Offers the way back.
    @Published var designPaused = false
    @Published var captureURL: URL?
    /// Where the preview came from. `.capture` is a region grab; the other
    /// two arrive via the + menu ("Files and folders"). A `.file` is anything
    /// that isn't an image — previewed by its Finder icon and copied as a
    /// file URL rather than pixels.
    enum AttachmentKind { case capture, image, file }
    @Published var attachmentKind: AttachmentKind = .capture
    /// Everything added to the Capture tab that hasn't been ✕'d yet, oldest
    /// first. Exactly one is "current" — the one the big preview, the
    /// Original/Edited pair, the file watcher, and the clipboard all refer
    /// to (`captureImage` & friends). The rest wait in a strip of thumbnails
    /// beneath it; clicking one swaps it in. Each item remembers its own
    /// edited version and clipboard choice so switching back loses nothing.
    struct CaptureTrayItem: Identifiable, Equatable {
        let id = UUID()
        var image: NSImage
        /// Follows the file when it's renamed from the preview.
        var url: URL
        let kind: AttachmentKind
        var edited: NSImage?
        var choice: CaptureClipboardChoice = .edited
        static func == (a: CaptureTrayItem, b: CaptureTrayItem) -> Bool { a.id == b.id }
    }
    static let maxCaptureTray = 10
    @Published var captureTray: [CaptureTrayItem] = []
    @Published var captureTraySelection: UUID?
    @Published var captureHistory: [CaptureHistoryEntry] = []
    @Published var showingCaptureHistory = false
    @Published var captureHistorySearch = ""
    @Published var captureOCRBusy = false
    let captureOCRTracker = CaptureHistoryOCRTracker()
    /// Pictures the user dropped, pasted, or picked into the Ask tab so a
    /// question can be about them ("what's wrong in the second one?"). They
    /// ride along with every Ask until removed — captures stay on their own
    /// tab and never land here.
    struct AskAttachment: Identifiable, Equatable {
        let id = UUID()
        let image: NSImage
        let name: String
        static func == (a: AskAttachment, b: AskAttachment) -> Bool { a.id == b.id }
    }
    static let maxAskAttachments = 10
    @Published var askAttachments: [AskAttachment] = []
    @Published var askAttachmentsCollapsed = false
    static let askProviderKey = "peeky.ask.provider"
    @Published var askAIProvider = CodeAIProvider(
        rawValue: UserDefaults.standard.string(forKey: askProviderKey) ?? ""
    ) ?? .claude {
        didSet {
            UserDefaults.standard.set(askAIProvider.rawValue, forKey: Self.askProviderKey)
        }
    }
    var askAcceptsImages: Bool { true }
    /// Every answered question, newest first — survives closing Peeky.
    @Published var askHistory: [AskHistoryEntry] = []
    /// The Ask tab is showing the History list instead of the current Q&A.
    @Published var showingAskHistory = false
    /// The Q&A on screen came back from History: show its text even when
    /// answers are normally spoken rather than shown.
    @Published var restoredFromHistory = false
    @Published var historySearch = ""
    /// The latest saved markup, produced by Peeky's inline editor or reloaded
    /// after the file changes in another app.
    @Published var editedCaptureImage: NSImage?
    /// The current capture is showing Peeky's inline markup tools.
    @Published var captureEditing = false {
        didSet { onCaptureEditingChanged?(captureEditing) }
    }
    /// A tab picked by hand. Capture means the screenshots, so it also leaves Design.
    func open(_ picked: AssistantTab) {
        if picked == .captureDictate && designing {
            // Picking Capture while in Design leaves it; coming from another tab only covers it.
            designing = false
            designPaused = tab != .captureDictate
        }
        tab = picked
    }
    /// Which version is on the clipboard once there are two to choose from.
    /// Defaults to the edited one, since that's what the user just changed.
    @Published var clipboardChoice: CaptureClipboardChoice = .edited
    /// The version that should actually ride the clipboard right now.
    var imageForClipboard: NSImage? {
        clipboardChoice == .edited ? (editedCaptureImage ?? captureImage) : captureImage
    }
    /// True while Peeky is reading an answer aloud.
    @Published var isSpeaking = false
    /// Break coach: whether it's on, the countdown label, and the check-in
    /// text while one is waiting to be answered.
    @Published var coachEnabled = true
    @Published var coachCountdown = "25:00"
    @Published var coachMessage: String?
    var onToggleCoach: (() -> Void)?
    var onCoachBreak: (() -> Void)?
    var onCoachSnooze: (() -> Void)?
    /// Whether the Ask tab shows replies as text instead of speaking them
    /// (⌥⌘C questions land here too). Off by default — Peeky reads replies
    /// aloud unless the user turns "Read Response" on to read them itself.
    /// Persisted so the choice sticks between launches.
    @Published var textOnlyMode: Bool = UserDefaults.standard.object(forKey: AssistantState.textOnlyModeKey) as? Bool ?? false {
        didSet { UserDefaults.standard.set(textOnlyMode, forKey: AssistantState.textOnlyModeKey) }
    }
    private static let textOnlyModeKey = "assistantTextOnlyMode"
    /// True while the panel is stretched taller to give a long answer more
    /// room, instead of leaving it all in a small scrolling area.
    @Published var size: PanelSize = .normal
    /// Whether there's already room for a long answer. Both the wide tall
    /// card and the half column are full height; only the short default
    /// card isn't.
    var isTall: Bool { size != .normal }
    /// True whenever a request is in flight or speech is playing — i.e. when
    /// the Stop button should be shown.
    var canStop: Bool { status == .thinking || status == .listening || isSpeaking }
    var onSubmit: ((String) -> Void)?
    /// Talk tab: a command for Peeky to carry out on the Mac.
    var onDo: ((String) -> Void)?
    var onStop: (() -> Void)?
    /// Re-copies the current capture + dictation pair to the clipboard.
    var onCopyAgain: (() -> Void)?
    /// Flyer Maker: opens the rendered poster in Peeky Capture.
    var onFlyerOpenInCapture: ((NSImage, URL) -> Void)?
    /// Saves pixels produced by Peeky's inline capture editor.
    var onSaveCaptureEdit: ((NSImage) -> Bool)?
    /// Prevents annotation drags from moving the containing borderless panel.
    var onCaptureEditingChanged: ((Bool) -> Void)?
    /// Dismisses the capture preview (the file on disk is untouched) and
    /// stops watching it for external edits.
    var onDismissCapture: (() -> Void)?
    /// Drops just one version (original or edited) from the pair, keeping
    /// the other and the file watcher running.
    var onDiscardCaptureVersion: ((CaptureClipboardChoice) -> Void)?
    /// Double-click on the file name under the preview: renames the file on
    /// disk to the given name. Returns whether the rename took.
    var onRenameCapture: ((String) -> Bool)?
    /// Tray strip: make another added image the current one, or drop one
    /// (current or not) without touching the others.
    var onSelectCaptureItem: ((UUID) -> Void)?
    var onRemoveCaptureItem: ((UUID) -> Void)?
    /// Opens the macOS file picker so a file or folder from this Mac can be
    /// dropped into the capture preview (the + menu on Capture + Dictate).
    var onAttachFile: (() -> Void)?
    var onCopyCaptureText: (() -> Void)?
    var onAskAboutCapture: (() -> Void)?
    var onPasteCaptureToClaude: (() -> Void)?
    var onTriggerRegionCapture: (() -> Void)?
    var onTriggerWindowCapture: (() -> Void)?
    var onTriggerTimedCapture: ((Int) -> Void)?
    var onOpenCaptureHistory: ((CaptureHistoryEntry) -> Void)?
    var onDeleteCaptureHistory: ((CaptureHistoryEntry) -> Void)?
    var onClearCaptureHistory: (() -> Void)?
    /// The Ask tab's + menu: pick images for the attachment strip.
    var onAttachToAsk: (() -> Void)?
    /// History list actions; persistence lives with the controller.
    var onRestoreHistory: ((AskHistoryEntry) -> Void)?
    var onDeleteHistory: ((AskHistoryEntry) -> Void)?
    var onClearHistory: (() -> Void)?
    /// Files dropped on, or pasted into, the Ask tab.
    var onDropIntoAsk: (([URL]) -> Void)?
    var onPasteIntoAsk: (() -> Void)?
    /// Peeky Code: a folder or files dropped or picked for the project,
    /// re-reading it from disk after edits, letting it go, and asking.
    var onDropIntoCode: (([URL]) -> Void)?
    var onAttachCodeProject: (() -> Void)?
    var onAttachCodeImages: (() -> Void)?
    var onPasteCodeImage: (() -> Void)?
    /// Write `text` to the project file at `path` (relative to the root).
    var onSaveCodeFile: ((String, String) -> Void)?
    var onLSPFocusFile: ((String, String) -> Void)?
    var onLSPDocumentChange: ((String, String) -> Void)?
    var onLSPHover: ((String, Int, String) -> Void)?
    var onLSPDefinition: ((String, Int, String) -> Void)?
    /// Badge click: stop the language server (keep the project) or start it again.
    var onToggleLSP: (() -> Void)?
    /// Put a code block from an answer into the focused file. `find` is the
    /// block that preceded it in the answer, if any — the code to replace.
    var onApplyCodeBlock: ((_ code: String, _ find: String?, _ path: String) -> Void)?
    var onReloadCodeProject: (() -> Void)?
    var onRemoveCodeProject: (() -> Void)?
    var onAskCode: ((String) -> Void)?
    /// Code tab tool buttons: run the named extension formatter / linter
    /// on the focused file.
    var onFormatCode: ((_ formatterID: String, _ path: String) -> Void)?
    var onLintCode: ((_ linterID: String, _ path: String) -> Void)?
    /// Extensions tab: fire an extension verb by hand (no planner).
    var onRunExtensionAction: ((_ verb: String, _ params: [String: String]) -> Void)?
    /// Mic button: starts recording (a question on the Ask tab, a dictation
    /// on Capture + Dictate), or stops and finishes it if already recording.
    var onToggleRecording: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onMinimize: (() -> Void)?
    /// Header ↻ and ⏻: quit and reopen the installed build (so a fresh
    /// `build-app.sh` takes effect without a terminal), or just quit — the
    /// app has no Dock icon or menu bar, so these are the only way out.
    var onRelaunch: (() -> Void)?
    var onQuit: (() -> Void)?
    var onRestore: (() -> Void)?
    /// Left-edge chevron: shrinks to the strip, or grows back from it.
    var onToggleStrip: (() -> Void)?
    /// Strip's leading phase icon: folds the strip to half width, or back.
    var onToggleStripFold: (() -> Void)?
    /// Sets the card size (half / normal / tall) and resizes the window to match.
    var onSetSize: ((PanelSize) -> Void)?
    /// Live corner-drag resize: called continuously with the cumulative drag
    /// translation, then once more with `nil` when the drag ends.
    var onResize: ((PanelResizeCorner, CGSize?) -> Void)?
}

/// `frame` shrunk (never grown) to fit inside `visible`, then moved inside
/// it with the panel's 8pt edge inset on every side. The whole window — card
/// and glow — ends up on the screen. Pure, so the clamp can be unit-tested;
/// callers pass a real screen's visibleFrame.
@MainActor
func clampedPanelFrame(_ frame: NSRect, within visible: NSRect) -> NSRect {
    let inset = AssistantPanelController.edgeInset
    let size = NSSize(
        width: Swift.min(frame.width, Swift.max(visible.width - inset * 2, 0)),
        height: Swift.min(frame.height, Swift.max(visible.height - inset * 2, 0))
    )
    return NSRect(origin: AssistantPanelController.origin(frame.origin, of: size, keptWithin: visible),
                  size: size)
}

/// Floating, non-activating panel styled after a Rode Wireless Pro transmitter:
/// a dark, rounded square with a status readout.
@MainActor
final class AssistantPanelController {
    let state = AssistantState()
    private var panel: NSPanel?
    /// Called just before the panel closes so in-flight work can be stopped.
    var onHide: (() -> Void)?

    func show(near point: NSPoint, on screen: NSScreen) {
        let panel = ensurePanel()
        if state.collapsed { expand() }
        // The passed screen is where the caller wants the panel; if its
        // visibleFrame is unusable (seen mid display change), fall back to
        // the screen the panel was last on, then the main display, then the
        // first display AppKit lists.
        let visible = Self.usableVisibleFrame(of: screen)
            ?? Self.usableVisibleFrame(for: panel)
            ?? screen.visibleFrame
        // Respect wherever the user dragged the panel — including onto another
        // display — as long as all of it can be seen. A panel left hanging
        // off an edge is pulled back onto the display showing most of it: a
        // break check-in with half its words past the screen edge can't be
        // read. Off every display entirely, or on a fresh open, it starts at
        // bottom-center of the given screen. Only the card has to be seen:
        // its glow margin may hang past the edge, as it does at Full.
        if panel.isVisible, let home = Self.screenShowingMost(of: panel.frame) {
            let card = panel.frame.insetBy(dx: Self.glowMargin, dy: Self.glowMargin)
            let kept = Self.frame(card, keptWithin: home.visibleFrame)
            if kept != card {
                panel.setFrame(kept.insetBy(dx: -Self.glowMargin, dy: -Self.glowMargin), display: true, animate: false)
            }
        } else {
            // The hidden panel keeps the size it actually has — a tall card
            // or a hand-resized one — so restore the whole frame, not just
            // an origin, and shrink it if the display can't show all of it.
            let frame = clampedPanelFrame(NSRect(
                origin: NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.minY + 120),
                size: panel.frame.size
            ), within: visible)
            panel.setFrame(frame, display: false, animate: false)
        }
        panel.orderFrontRegardless()
    }

    /// The display whose visible area overlaps `frame` the most, or nil when
    /// the frame is off every display.
    static func screenShowingMost(of frame: NSRect) -> NSScreen? {
        var best: (screen: NSScreen, area: CGFloat)?
        for screen in NSScreen.screens {
            let overlap = screen.visibleFrame.intersection(frame)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > 0, area > (best?.area ?? 0) { best = (screen, area) }
        }
        return best?.screen
    }

    /// `frame` moved (never resized) so it sits inside `visible` with the
    /// same 8pt margin the size presets use. When it's too big to fit, the
    /// left and top edges win — that's where the header and its controls are.
    static func frame(_ frame: NSRect, keptWithin visible: NSRect, margin: CGFloat = 8) -> NSRect {
        var origin = frame.origin
        origin.x = max(min(origin.x, visible.maxX - frame.width - margin), visible.minX + margin)
        origin.y = max(origin.y, visible.minY + margin)
        origin.y = min(origin.y, visible.maxY - frame.height - margin)
        return NSRect(origin: origin, size: frame.size)
    }

    /// `screen`'s visible frame, or nil when it is zero or doesn't overlap
    /// the screen — both seen while display parameters change.
    static func usableVisibleFrame(of screen: NSScreen) -> NSRect? {
        let visible = screen.visibleFrame
        return visible.isEmpty || !visible.intersects(screen.frame) ? nil : visible
    }

    /// The visible frame of the display to use for the panel: the screen it
    /// is (or was last) on, else the main display, else the first display
    /// AppKit lists. Missing visible frames are skipped, not clamped to.
    static func usableVisibleFrame(for panel: NSPanel?) -> NSRect? {
        var candidates: [NSScreen] = []
        if let screen = panel?.screen { candidates.append(screen) }
        if let main = NSScreen.main { candidates.append(main) }
        candidates.append(contentsOf: NSScreen.screens)
        for screen in candidates {
            if let visible = usableVisibleFrame(of: screen) { return visible }
        }
        return nil
    }

    /// Parks the panel in the top-right corner of `screen` — the resting spot
    /// for a fresh region capture, so the preview lands somewhere predictable
    /// and out of the way of what was just captured. Leaves the dot/strip
    /// states, keeps the current card size, and never shrinks a tall panel.
    func showInCorner(on screen: NSScreen) {
        let panel = ensurePanel()
        // Flip the flags directly instead of expand()/toggleStrip(), which
        // each animate — one instant frame change covers every start state.
        let wasSmall = state.collapsed || state.strip
        state.collapsed = false
        state.strip = false
        let visible = screen.visibleFrame
        let size: NSSize
        if !panel.isVisible || wasSmall {
            size = savedFrame?.size ?? Self.frameSize(for: state.size, on: screen)
        } else {
            size = panel.frame.size
        }
        savedFrame = nil
        let margin: CGFloat = 12 - Self.glowMargin
        let origin = NSPoint(
            x: visible.maxX - size.width - margin,
            y: visible.maxY - size.height - margin
        )
        // Snap, don't glide — the preview should be in the corner the instant
        // the mouse is released.
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
        panel.orderFrontRegardless()
    }

    /// Opens the panel already shrunk to the one-line strip, parked at the
    /// bottom-center of `screen` — the resting state for a phone-driven TALK
    /// session, where the Mac panel is only glanced at, not worked in. The
    /// chevron on the strip still restores the full card.
    func showAsStrip(on screen: NSScreen) {
        let panel = ensurePanel()
        let wasCollapsed = state.collapsed
        if wasCollapsed { state.collapsed = false }
        if !state.strip {
            // `minimize()` already saved the full card frame. Do not replace
            // it with the dot's 56×56 frame when moving dot → strip, or the
            // strip chevron will restore a tiny square instead of the card.
            if panel.isVisible && !wasCollapsed { savedFrame = panel.frame }
            state.strip = true
        }
        let visible = screen.visibleFrame
        let origin = NSPoint(
            x: visible.midX - stripSize.width / 2,
            y: visible.minY + 16
        )
        panel.setFrame(NSRect(origin: origin, size: stripSize), display: true, animate: panel.isVisible)
        panel.orderFrontRegardless()
    }

    // Card is 960x220 by default (960x520 when stretched tall via the header
    // button); the window carries an extra margin so the outer glow isn't
    // clipped. The user can also freely drag any corner — see `resize(_:)`.
    static let glowMargin: CGFloat = 36
    /// Corner radius of the card itself.
    static let cardRadius: CGFloat = 28
    private static let expandedSize = NSSize(width: 960 + glowMargin * 2, height: 220 + glowMargin * 2)
    private static let tallSize = NSSize(width: 960 + glowMargin * 2, height: 520 + glowMargin * 2)
    /// Half the tall card's width, at its full height.
    private static let halfSize = NSSize(width: 480 + glowMargin * 2, height: 520 + glowMargin * 2)
    private static func frameSize(for size: PanelSize, on screen: NSScreen?) -> NSSize {
        switch size {
        case .half: return halfSize
        case .normal: return expandedSize
        case .tall: return tallSize
        case .full:
            // The whole screen, edge to edge, never smaller than Tall. The
            // window is oversized by the glow margin so that hangs past the
            // screen edges and the card itself sits `edgeInset` from them.
            let visible = (screen ?? NSScreen.main)?.visibleFrame.size ?? tallSize
            let extra = (glowMargin - edgeInset) * 2
            return NSSize(width: max(tallSize.width, visible.width + extra), height: max(tallSize.height, visible.height + extra))
        }
    }
    /// Gap kept between a window and the screen edge — or, for a window
    /// bigger than the screen, between the card and the screen edge.
    static let edgeInset: CGFloat = 8
    /// Where a window of `size` goes, starting from `origin`, so it stays
    /// `edgeInset` inside `visible`. A window wider or taller than the
    /// screen — Full, with its glow margin past the edges — is centered on
    /// that axis instead, so the card sits evenly inside the screen.
    static func origin(_ origin: NSPoint, of size: NSSize, keptWithin visible: NSRect) -> NSPoint {
        func place(_ value: CGFloat, length: CGFloat, from lo: CGFloat, to hi: CGFloat) -> CGFloat {
            let low = lo + edgeInset, high = hi - length - edgeInset
            return high >= low ? Swift.min(Swift.max(value, low), high) : (lo + hi - length) / 2
        }
        return NSPoint(x: place(origin.x, length: size.width, from: visible.minX, to: visible.maxX),
                       y: place(origin.y, length: size.height, from: visible.minY, to: visible.maxY))
    }
    private static let collapsedSize = NSSize(width: 56, height: 56)
    private static let fullStripSize = NSSize(width: 420 + glowMargin * 2, height: 52 + glowMargin * 2)
    private static let foldedStripSize = NSSize(width: 210 + glowMargin * 2, height: 52 + glowMargin * 2)
    private var stripSize: NSSize { state.stripFolded ? Self.foldedStripSize : Self.fullStripSize }
    private static let minPanelSize = NSSize(width: 480 + glowMargin * 2, height: 160 + glowMargin * 2)
    private static let maxPanelSize = NSSize(width: 2400, height: 1600)
    /// Full frame just before minimizing, so restoring puts it back exactly
    /// (including any manual corner-resize) rather than snapping to a preset.
    private var savedFrame: NSRect?
    private var resizeStartFrame: NSRect?
    /// Where on the bottom grip the pointer landed (screen y minus edge y),
    /// so an edge drag moves the edge by exactly the hand's motion.
    private var resizeGrabOffset: CGFloat?

    /// Shrinks the panel in place to a one-line bar, or restores it. The bar
    /// keeps the panel's top-right corner — where the chevron is — so it
    /// stays under the pointer; the corner dot (`minimize`) is for getting
    /// it out of the way.
    func toggleStrip() {
        guard let panel, !state.collapsed else { return }
        if state.strip {
            state.strip = false
            let size = savedFrame?.size ?? Self.expandedSize
            let screen = panel.screen ?? NSScreen.main
            let visible = screen?.visibleFrame ?? .zero
            var origin = NSPoint(x: panel.frame.maxX - size.width, y: panel.frame.maxY - size.height)
            origin = Self.origin(origin, of: size, keptWithin: visible)
            panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
        } else {
            savedFrame = panel.frame
            state.strip = true
            let origin = NSPoint(x: panel.frame.maxX - stripSize.width, y: panel.frame.maxY - stripSize.height)
            panel.setFrame(NSRect(origin: origin, size: stripSize), display: true, animate: true)
        }
    }

    /// Folds the strip to half its width, or unfolds it. The right edge —
    /// where the chevron is — stays put.
    func toggleStripFold() {
        guard let panel, state.strip, !state.collapsed else { return }
        state.stripFolded.toggle()
        let origin = NSPoint(x: panel.frame.maxX - stripSize.width, y: panel.frame.maxY - stripSize.height)
        panel.setFrame(NSRect(origin: origin, size: stripSize), display: true, animate: true)
    }

    func minimize() {
        guard let panel, !state.collapsed else { return }
        savedFrame = state.strip ? (savedFrame ?? panel.frame) : panel.frame
        state.strip = false
        state.collapsed = true
        let screen = panel.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let origin = NSPoint(
            x: visible.maxX - Self.collapsedSize.width - 12,
            y: visible.minY + 12
        )
        panel.setFrame(NSRect(origin: origin, size: Self.collapsedSize), display: true, animate: true)
    }

    func expand() {
        guard let panel else { return }
        // A panel can be ordered in yet sit off every display — say the
        // display it was parked on was unplugged. EXPAND has to pull it
        // back instead of doing nothing because it isn't in the corner dot.
        let offEveryScreen = Self.screenShowingMost(of: panel.frame) == nil
        guard state.collapsed || offEveryScreen else { return }
        guard let visible = Self.usableVisibleFrame(for: panel) else { return }
        let wasCollapsed = state.collapsed
        state.collapsed = false
        // Restore the saved frame only while a display still shows part of
        // it; after a display change it would put the card off screen
        // again. Otherwise start from the same bottom-center spot a fresh
        // show uses. A visible-but-off-screen panel keeps the size the user
        // gave it and is simply pulled back inside.
        // A saved frame no bigger than the corner dot was captured mid-
        // animation; restoring it would leave the dot where the card should be.
        let saved = savedFrame.flatMap {
            Self.screenShowingMost(of: $0) != nil
                && $0.width > Self.collapsedSize.width && $0.height > Self.collapsedSize.height ? $0 : nil
        }
        let size: NSSize
        let origin: NSPoint
        if let saved {
            size = saved.size
            origin = saved.origin
        } else if wasCollapsed {
            size = Self.expandedSize
            origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 120)
        } else {
            size = panel.frame.size
            origin = panel.frame.origin
        }
        panel.setFrame(clampedPanelFrame(NSRect(origin: origin, size: size), within: visible),
                       display: true, animate: true)
    }

    /// Brings the panel to its full card: out of the corner dot, out of the
    /// strip, and stretched tall. Used when an answer is about to land that
    /// was asked from the phone — the user is looking at the Mac only to read
    /// it, so a dot or a one-line bar would hide the very thing they want.
    func presentFull(near point: NSPoint, on screen: NSScreen) {
        show(near: point, on: screen)
        if state.strip { toggleStrip() }
        growIfNeeded()
    }

    /// Stretches the panel taller (or back to normal) in place, growing
    /// upward so the bottom edge — closest to wherever the user is
    /// working — doesn't shift. Keeps whatever width the user last set.
    /// Grows the panel if it isn't already tall. Used when something arrives
    /// that has to be read rather than glanced at — a copied passage lands in
    /// a panel sized for one line of status and is otherwise clipped away
    /// entirely, header showing and nothing beneath it.
    /// Never changes a layout the user chose that already has room: the half
    /// column is full height and stays a half column.
    func growIfNeeded() {
        guard !state.isTall else { return }
        setSize(.tall)
    }

    func setSize(_ size: PanelSize) {
        guard let panel, !state.collapsed, !state.strip else { return }
        let wasHalf = state.size == .half
        let wasFull = state.size == .full
        state.size = size
        let screen = panel.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let target = Self.frameSize(for: size, on: screen)
        let height = target.height
        // Width only changes when entering or leaving the half column or
        // the full screen; the other two keep whatever width the user
        // dragged out. The right edge stays put so a panel parked at the
        // screen edge stays there.
        let width = (size == .half || wasHalf || size == .full || wasFull) ? target.width : panel.frame.width
        var origin = panel.frame.origin
        origin.x = panel.frame.maxX - width
        origin = Self.origin(origin, of: NSSize(width: width, height: height), keptWithin: visible)
        panel.setFrame(NSRect(x: origin.x, y: origin.y, width: width, height: height),
                        display: true, animate: true)
    }

    /// Live corner-drag resize. `translation` is the cumulative drag offset
    /// from where this drag started (SwiftUI, down-positive); `nil` means the
    /// drag just ended. The opposite corner stays anchored in place.
    func resize(_ corner: PanelResizeCorner, translation: CGSize?) {
        guard let panel else { return }
        guard let translation else {
            resizeStartFrame = nil
            resizeGrabOffset = nil
            // Keep the size switch honest after a manual drag: snap to the
            // nearest preset.
            let f = panel.frame
            if f.width < (Self.halfSize.width + Self.expandedSize.width) / 2 {
                state.size = .half
            } else if f.height > (Self.expandedSize.height + Self.tallSize.height) / 2 {
                let full = Self.frameSize(for: .full, on: panel.screen).height
                state.size = f.height > (Self.tallSize.height + full) / 2 ? .full : .tall
            } else {
                state.size = .normal
            }
            return
        }
        guard !state.collapsed, !state.strip else { return }
        let start = resizeStartFrame ?? panel.frame
        resizeStartFrame = start

        let original = corner.point(in: start)
        let dragged: NSPoint
        if corner.isEdge {
            // The grip rides on the edge it moves, so a gesture translation
            // measured in its own space chases itself and stutters. Track the
            // pointer in screen space instead — the edge simply follows the
            // mouse, keeping the grab offset from where the drag began.
            let mouse = NSEvent.mouseLocation
            if corner == .leading {
                if resizeGrabOffset == nil { resizeGrabOffset = mouse.x - original.x }
                dragged = NSPoint(x: mouse.x - (resizeGrabOffset ?? 0), y: original.y)
            } else {
                if resizeGrabOffset == nil { resizeGrabOffset = mouse.y - original.y }
                dragged = NSPoint(x: original.x, y: mouse.y - (resizeGrabOffset ?? 0))
            }
        } else {
            // Flip the y sign: SwiftUI's translation is down-positive,
            // AppKit's window coordinates are up-positive.
            dragged = NSPoint(x: original.x + translation.width, y: original.y - translation.height)
        }

        let screen = panel.screen ?? NSScreen.main
        let frame = corner.resizedFrame(from: start, dragged: dragged, minimum: Self.minPanelSize,
                                        maximum: Self.maxPanelSize, visible: screen?.visibleFrame ?? start)
        guard frame != panel.frame else { return }
        // No implicit animation: the frame must land on the very event that
        // moved the pointer or the edge lags a beat behind the hand.
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        panel.setFrame(frame, display: true)
        NSAnimationContext.endGrouping()
    }

    func hide() {
        resizeStartFrame = nil
        resizeGrabOffset = nil
        onHide?()
        panel?.orderOut(nil)
        state.status = .idle
        state.transcript = ""
        state.answer = ""
        state.errorText = nil
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    /// Quits and reopens whatever is installed at this app's path — the
    /// one-click version of `osascript -e 'quit app "MyClicky"'; open …`.
    /// A detached shell waits for this process to actually exit before
    /// calling `open`, otherwise `open` would just re-activate the old one.
    static func relaunch() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let path = Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "'\\''")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.1; done; /usr/bin/open '\(path)'"]
        do {
            try task.run()
        } catch {
            NSLog("Relaunch failed to start helper: \(error)")
            return
        }
        NSApp.terminate(nil)
    }
    var frame: NSRect? { panel?.frame }
    /// The display the panel is showing on — where the user has chosen to work.
    var screen: NSScreen? {
        guard let panel, panel.isVisible else { return nil }
        return panel.screen ?? NSScreen.screens.first { $0.frame.intersects(panel.frame) }
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let content = AssistantPanelView(state: state)
        let hosting = NSHostingController(rootView: content)
        let panel = KeyablePanel(
            contentRect: NSRect(origin: .zero, size: Self.expandedSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = hosting
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.setContentSize(Self.expandedSize)
        panel.enableTransparentMarginPassthrough(
            interactiveRegion: { [weak state] point, bounds in
                guard let state else { return true }
                if state.collapsed {
                    return true
                }
                let card = bounds.insetBy(dx: Self.glowMargin, dy: Self.glowMargin)
                let radius: CGFloat = state.strip ? 16 : Self.cardRadius
                return NSBezierPath(roundedRect: card, xRadius: radius, yRadius: radius).contains(point)
            },
            shouldLowerForBackgroundClick: { [weak state] in
                state?.shouldLowerForBackgroundClick == true
            }
        )
        panel.isTitleArea = { [weak state, weak panel] point in
            guard let state, !state.collapsed, !state.strip, let content = panel?.contentView else { return false }
            let card = content.bounds.insetBy(dx: Self.glowMargin, dy: Self.glowMargin)
            let fromTop = card.maxY - point.y
            // The top edge and the corners are resize grips.
            return fromTop > 9 && fromTop < KeyablePanel.titleStripHeight
                && point.x > card.minX + 32 && point.x < card.maxX - 32
        }
        state.onCaptureEditingChanged = { [weak panel] editing in
            panel?.isMovableByWindowBackground = !editing
            if editing { panel?.makeKey() }
        }
        state.onDismiss = { [weak self] in self?.hide() }
        state.onRelaunch = { Self.relaunch() }
        state.onQuit = { NSApp.terminate(nil) }
        state.onMinimize = { [weak self] in self?.minimize() }
        state.onRestore = { [weak self] in self?.expand() }
        state.onToggleStrip = { [weak self] in self?.toggleStrip() }
        state.onToggleStripFold = { [weak self] in self?.toggleStripFold() }
        state.onSetSize = { [weak self] size in self?.setSize(size) }
        state.onResize = { [weak self] corner, translation in self?.resize(corner, translation: translation) }
        panel.onCancel = { [weak self] in
            guard let self, self.state.canStop else { return false }
            self.state.onStop?()
            return true
        }
        panel.onPaste = { [weak self] in
            guard let self else { return false }
            if self.state.tab == .terminal {
                // ⌘V reaches the shell whatever has focus, so give the
                // terminal focus too — otherwise the Return that follows
                // lands on the SwiftUI host, beeps, and the command sits
                // there until the user clicks into the terminal.
                let view = self.state.terminal.view
                if let window = view.window, window.firstResponder !== view {
                    window.makeFirstResponder(view)
                }
                view.paste(self)
                return true
            }
            guard self.state.tab == .code else { return false }
            let board = NSPasteboard.general
            // Text on the clipboard means a normal paste into a field; only
            // a bare image (a Capture, a screenshot) becomes an attachment.
            guard board.string(forType: .string) == nil,
                  board.canReadObject(forClasses: [NSImage.self], options: nil) else { return false }
            self.state.onPasteCodeImage?()
            return true
        }
        panel.onUnhandledKey = { [weak self] event in
            guard let self, self.state.tab == .terminal else { return false }
            let view = self.state.terminal.view
            guard let window = view.window, !view.isHiddenOrHasHiddenAncestor,
                  // Already the terminal's: it chose to pass the key up, so
                  // let AppKit have it rather than loop it back.
                  window.firstResponder !== view,
                  window.makeFirstResponder(view) else { return false }
            view.keyDown(with: event)
            return true
        }
        panel.onFind = { [weak self] in
            guard let self, self.state.tab == .code, self.state.codeFocusedFile != nil else { return false }
            self.state.codeViewerCollapsed = false
            self.state.codeFindVisible = true
            self.state.codeFindFocusRequest += 1
            return true
        }
        panel.onClear = { [weak self] in
            guard let self, self.state.tab == .terminal else { return false }
            self.state.terminal.clearScreen()
            return true
        }
        panel.onToggleCodeExpand = { [weak self] in
            guard let self, self.state.tab == .code, self.state.codeFocusedFile != nil,
                  !self.state.codeViewerCollapsed else { return false }
            self.state.codeViewerExpanded.toggle()
            return true
        }
        panel.onCodeZoom = { [weak self] steps in
            guard let self, self.state.tab == .code, self.state.codeFocusedFile != nil,
                  !self.state.codeViewerCollapsed else { return false }
            self.state.zoomCode(by: steps)
            return true
        }
        // Track which display the panel lives on, including hand drags, so
        // the phone's screen switch can follow reality.
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteScreenChange() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.noteScreenChange() }
        }
        self.panel = panel
        return panel
    }

    // MARK: - Display switching (the phone's SCREEN lever)

    /// Fires with the 1-based index of the display the panel is on whenever
    /// that changes (or nil when hidden). Indexes follow `NSScreen.screens`,
    /// where the built-in display is first when present.
    var onScreenChange: ((Int?) -> Void)?
    private var lastReportedScreen: Int?
    /// Where the panel last sat on each display, keyed by display ID, so
    /// flipping back lands it exactly where it was left.
    private var framePerDisplay: [CGDirectDisplayID: NSRect] = [:]

    /// 1-based index of the display the panel is currently on, or nil.
    var currentScreenIndex: Int? {
        guard let screen else { return nil }
        return NSScreen.screens.firstIndex(of: screen).map { $0 + 1 }
    }

    private func noteScreenChange() {
        guard let panel, panel.isVisible, let screen else { return }
        if let id = Self.displayID(of: screen) { framePerDisplay[id] = panel.frame }
        let index = currentScreenIndex
        guard index != lastReportedScreen else { return }
        lastReportedScreen = index
        onScreenChange?(index)
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    /// Moves the panel to display `index` (1-based). Restores wherever it
    /// last sat on that display; the first visit lands bottom-centre. Keeps
    /// the current card size and leaves dot/strip states alone. Returns the
    /// screen it landed on, or nil when there is no such display.
    @discardableResult
    func move(toScreenIndex index: Int) -> NSScreen? {
        let screens = NSScreen.screens
        guard index >= 1, index <= screens.count else { return nil }
        let target = screens[index - 1]
        let panel = ensurePanel()
        if let current = screen, let id = Self.displayID(of: current) { framePerDisplay[id] = panel.frame }
        if state.collapsed { expand() }
        let visible = target.visibleFrame
        let size = panel.frame.size
        var origin: NSPoint
        if let id = Self.displayID(of: target), let saved = framePerDisplay[id], saved.size == size {
            origin = saved.origin
        } else {
            origin = NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 120)
        }
        origin = Self.origin(origin, of: size, keptWithin: visible)
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: panel.isVisible)
        panel.orderFrontRegardless()
        noteScreenChange()
        return target
    }
}

final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// AppKit would push a window that pokes past the screen edge back
    /// inside. At Full only the transparent glow margin pokes out, and it
    /// must stay there or the card creeps in from the edges.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    private var mouseInteractionRegion: ((NSPoint, NSRect) -> Bool)?
    private var shouldLowerForBackgroundClick: (() -> Bool)?
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var mousePassthroughTimer: Timer?
    /// Open/save panels are hosted by an AppKit service process. Their clicks
    /// therefore arrive through the global monitor and otherwise look like
    /// clicks in a background app.
    private var nativeDialogDepth = 0
    /// Where the last mouse-down in another app landed. Set on the press,
    /// judged on the release: a press-and-release in place is a click on a
    /// background window (lower the panel so that app comes forward); a
    /// press that travels is a drag — usually a Finder folder heading for
    /// the Code tab — and the panel must stay in front to catch the drop.
    private var backgroundPressOrigin: NSPoint?
    /// Pointer travel, in points, past which a background press counts as a drag.
    static let backgroundDragSlop: CGFloat = 4
    /// Return true to consume Esc (e.g. to stop an in-flight answer) instead of closing.
    var onCancel: (() -> Bool)?
    /// ⌘V anywhere in the panel. Return true for terminal paste or a Code
    /// image attachment; false lets the focused field paste text.
    var onPaste: (() -> Bool)?
    /// A key press nothing in the panel handled — typically Return or a
    /// letter typed while the SwiftUI host, not a field, has focus. Return
    /// true to take it (the Terminal tab hands it to the shell); false lets
    /// AppKit beep as usual.
    var onUnhandledKey: ((NSEvent) -> Bool)?
    /// ⌘F anywhere in the panel. Return true when a find bar took it.
    var onFind: (() -> Bool)?
    /// ⌘K. Return true when a terminal took it as "clear".
    var onClear: (() -> Bool)?
    /// ⇧⌘↩ on the Code tab. Return true when the file preview took it as
    /// "expand/restore".
    var onToggleCodeExpand: (() -> Bool)?
    /// ⌘+/⌘-/⌘0 in the Code editor. Positive/negative values zoom; zero resets.
    var onCodeZoom: ((Int) -> Bool)?

    /// Height of the card's top row, which drags the window like a title bar.
    static let titleStripHeight: CGFloat = 56
    /// Whether a press at this window point may start a window drag.
    var isTitleArea: ((NSPoint) -> Bool)?
    /// Where the pointer is on screen; tests replace it.
    var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }
    /// The pointer and window origin at a title press, and whether it has become a drag.
    private var titlePress: (pointer: NSPoint, origin: NSPoint, dragging: Bool)?

    /// AppKit's background dragging does not move this window through its SwiftUI content,
    /// so the top row moves it here. A press that stays put still clicks as usual.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            titlePress = isTitleArea?(event.locationInWindow) == true
                ? (pointerLocation(), frame.origin, false) : nil
        case .leftMouseDragged:
            if var press = titlePress {
                let pointer = pointerLocation()
                let dx = pointer.x - press.pointer.x, dy = pointer.y - press.pointer.y
                if press.dragging || hypot(dx, dy) > Self.backgroundDragSlop {
                    press.dragging = true
                    titlePress = press
                    setFrameOrigin(NSPoint(x: press.origin.x + dx, y: press.origin.y + dy))
                    return
                }
            }
        case .leftMouseUp:
            let dragged = titlePress?.dragging == true
            titlePress = nil
            // Let go far outside, so a button where the drag began does not fire.
            if dragged, let away = NSEvent.mouseEvent(
                with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000),
                modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                windowNumber: windowNumber, context: nil, eventNumber: event.eventNumber,
                clickCount: event.clickCount, pressure: 0) {
                super.sendEvent(away)
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    func enableTransparentMarginPassthrough(
        interactiveRegion: @escaping (NSPoint, NSRect) -> Bool,
        shouldLowerForBackgroundClick: @escaping () -> Bool = { true }
    ) {
        mouseInteractionRegion = interactiveRegion
        self.shouldLowerForBackgroundClick = shouldLowerForBackgroundClick
        acceptsMouseMovedEvents = true
        let localEvents: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: localEvents) { [weak self] event in
            if event.type == .mouseMoved {
                self?.refreshMousePassthrough()
            } else {
                self?.handleLocalMouseDown(in: event.window)
            }
            return event
        }
        let globalEvents: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown,
        ]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalEvents) { [weak self] event in
            if event.type == .mouseMoved {
                self?.refreshMousePassthrough()
            } else {
                self?.handleBackgroundMouse(event.type, at: NSEvent.mouseLocation)
            }
        }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshMousePassthrough()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        mousePassthroughTimer = timer
        refreshMousePassthrough()
    }

    func refreshMousePassthrough(at screenPoint: NSPoint = NSEvent.mouseLocation) {
        guard let mouseInteractionRegion, isVisible else { return }
        let point = convertPoint(fromScreen: screenPoint)
        let ignore = !mouseInteractionRegion(point, contentView?.bounds ?? .zero)
        // Runs 20×/s; only poke AppKit when the answer actually changes.
        if ignoresMouseEvents != ignore { ignoresMouseEvents = ignore }
    }

    /// A mouse-down somewhere in this app. Only a click on the panel itself
    /// brings it forward: clicks in the app's other windows — the "Choose a
    /// project" open dialog, alerts — must not shove the panel on top of
    /// them, or the dialog vanishes behind it mid-use.
    func handleLocalMouseDown(in window: NSWindow?) {
        guard window === self else { return }
        raiseForPanelInteraction()
    }

    /// A mouse press or release in another app. See `backgroundPressOrigin`.
    func handleBackgroundMouse(_ type: NSEvent.EventType, at location: NSPoint) {
        guard nativeDialogDepth == 0 else {
            backgroundPressOrigin = nil
            return
        }
        switch type {
        case .leftMouseDown:
            backgroundPressOrigin = location
        case .leftMouseUp:
            guard let origin = backgroundPressOrigin else { return }
            backgroundPressOrigin = nil
            if hypot(location.x - origin.x, location.y - origin.y) < Self.backgroundDragSlop {
                lowerForBackgroundInteraction()
            }
        case .rightMouseDown, .otherMouseDown:
            backgroundPressOrigin = nil
            lowerForBackgroundInteraction()
        default:
            break
        }
    }

    func raiseForPanelInteraction() {
        level = .floating
        orderFrontRegardless()
    }

    func lowerForBackgroundInteraction() {
        guard nativeDialogDepth == 0, isVisible, shouldLowerForBackgroundClick?() == true else { return }
        level = .normal
        orderBack(nil)
    }

    func beginNativeDialog() {
        nativeDialogDepth += 1
        backgroundPressOrigin = nil
    }

    func endNativeDialog() {
        nativeDialogDepth = max(0, nativeDialogDepth - 1)
        backgroundPressOrigin = nil
        if nativeDialogDepth == 0 { raiseForPanelInteraction() }
    }

    deinit {
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        mousePassthroughTimer?.invalidate()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if flags == [.command], key == "v", onPaste?() == true {
            return true
        }
        if flags == [.command], key == "f", onFind?() == true {
            return true
        }
        if flags == [.command], key == "k", onClear?() == true {
            return true
        }
        if flags == [.command, .shift], key == "\r", onToggleCodeExpand?() == true {
            return true
        }
        let zoomFlags = flags == [.command] || flags == [.command, .shift]
        if zoomFlags, (key == "+" || key == "="), onCodeZoom?(1) == true {
            return true
        }
        if zoomFlags, key == "-", onCodeZoom?(-1) == true {
            return true
        }
        if flags == [.command], key == "0", onCodeZoom?(0) == true {
            return true
        }
        if super.performKeyEquivalent(with: event) { return true }
        // Peeky is a non-activating panel with no menu bar of its own, so
        // the Edit-menu shortcuts never arrive on their own. Send the
        // standard actions to whatever text field has focus.
        let action: Selector? = switch (key, flags) {
        case ("v", [.command]): #selector(NSText.paste(_:))
        case ("c", [.command]): #selector(NSText.copy(_:))
        case ("x", [.command]): #selector(NSText.cut(_:))
        case ("a", [.command]): #selector(NSText.selectAll(_:))
        case ("z", [.command]): Selector(("undo:"))
        case ("z", [.command, .shift]): Selector(("redo:"))
        default: nil
        }
        if let action, let responder = firstResponder, responder.responds(to: action) {
            return NSApp.sendAction(action, to: responder, from: self)
        }
        return false
    }

    override func cancelOperation(_ sender: Any?) {
        if onCancel?() == true { return }
        orderOut(nil)
    }

    /// NSWindow's default beeps for a key press no responder took.
    override func keyDown(with event: NSEvent) {
        if onUnhandledKey?(event) == true { return }
        super.keyDown(with: event)
    }
}

extension NSSavePanel {
    /// Presents an AppKit service-hosted picker without letting its clicks
    /// trigger Peeky's global "clicked another app" lowering behavior.
    func beginForPeeky(completionHandler: @escaping (NSApplication.ModalResponse) -> Void) {
        let peekyPanels = NSApp.windows.compactMap { $0 as? KeyablePanel }.filter(\.isVisible)
        peekyPanels.forEach { $0.beginNativeDialog() }
        NSApp.activate(ignoringOtherApps: true)
        begin { response in
            peekyPanels.forEach { $0.endNativeDialog() }
            completionHandler(response)
        }
    }
}

/// The text being typed into the panel's question field. It lives in its own
/// object, held by the panel as plain `@State` (not `@StateObject`, which
/// would subscribe the panel to it), so a keystroke re-renders only the
/// field and the send button — not the whole panel with its code editor,
/// file list and answer log, which is what made typing crawl.
final class QuestionDraft: ObservableObject {
    @Published var text = ""
}

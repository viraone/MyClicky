import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum DesignChatInput {
    static let lineHeight = 17.0
    static let maxLines = 20
    /// Lines the box shows after the handle was dragged `up` points from where it started (negative = dragged down).
    static func lines(start: Int, up: Double) -> Int {
        min(max(start + Int((up / lineHeight).rounded()), 1), maxLines)
    }
}

struct DesignChatPanel: View {
    @ObservedObject var model: DesignEditorModel
    @ObservedObject var chat: DesignChatModel
    @ObservedObject var settings: DesignChatSettings
    var width: CGFloat
    var isWide: Bool
    var onToggleWide: (() -> Void)?
    var onClose: () -> Void
    var pasteboard: NSPasteboard = .general
    @State private var showingSettings = false
    @State private var confirmation = ""
    @FocusState private var composerFocused: Bool
    @State private var pasteMonitor: Any?
    @AppStorage("designChatInputLines") private var inputLines = 1
    @State private var inputDragStart: Int?

    init(model: DesignEditorModel, chat: DesignChatModel, width: CGFloat = 300, isWide: Bool = false, onToggleWide: (() -> Void)? = nil, onClose: @escaping () -> Void) {
        self.model = model
        self.chat = chat
        self.width = width
        self.isWide = isWide
        self.onToggleWide = onToggleWide
        self.onClose = onClose
        _settings = ObservedObject(wrappedValue: chat.settings)
    }

    private var messages: [DesignChatModel.Message] {
        chat.messages(for: model.document.id)
    }

    private var footer: String {
        settings.provider.title
            + (settings.sendsPicture(for: settings.provider)
                ? " · sees this page"
                : " · reads the layers")
    }

    var body: some View {
        Group {
            if showingSettings {
                DesignChatSettingsView(settings: settings, onSaved: { confirmation = $0 }) {
                    showingSettings = false
                }
            } else {
                VStack(spacing: 0) {
                    header
                    Divider()
                    messageList
                    Divider()
                    if !confirmation.isEmpty {
                        Label(confirmation, systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.top, 8)
                            .task(id: confirmation) {
                                try? await Task.sleep(for: .seconds(6))
                                if !Task.isCancelled { confirmation = "" }
                            }
                    }
                    composer
                }
                .onDrop(of: [.fileURL, .image], isTargeted: nil, perform: drop)
                .onAppear {
                    if let old = pasteMonitor {
                        NSEvent.removeMonitor(old)
                    }
                    pasteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                        MainActor.assumeIsolated {
                            pasteImage(event) ? nil : event
                        }
                    }
                }
                .onDisappear {
                    if let old = pasteMonitor {
                        NSEvent.removeMonitor(old)
                        pasteMonitor = nil
                    }
                }
            }
        }
        .frame(width: width)
    }

    private var header: some View {
        HStack {
            Label("AI Chat", systemImage: "sparkles")
                .font(.headline)
            Spacer()
            if let onToggleWide {
                Button(action: onToggleWide) {
                    Image(systemName: isWide ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.plain)
                .help(isWide ? "Make the chat narrow" : "Make the chat wide")
            }
            Button(action: { chat.clear(model.document.id) }) {
                Image(systemName: "square.and.pencil")
            }
            .buttonStyle(.plain)
            .help("New chat")
            .disabled(messages.isEmpty || chat.busy)
            Button(action: onClose) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .help("Close AI Chat")
        }
        .padding(8)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if messages.isEmpty {
                        emptyState
                    }
                    ForEach(messages) { message in
                        row(message)
                    }
                    if chat.busy {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Working on it…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .onChange(of: messages.count) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: chat.busy) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(settings.provider.seesPictures
                 ? "Tell me what to change. I can see this page, and each reply is one Undo step."
                 : "Tell me what to change. I read this page's layers, and each reply is one Undo step.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if settings.key(for: settings.provider) == nil {
                Button("Add your \(settings.provider.title) key") {
                    showingSettings = true
                }
                .buttonStyle(.borderedProminent)
            }
            ForEach([
                "Make the headline bigger",
                "Tidy up the spacing and alignment",
                "Suggest a better colour scheme"
            ], id: \.self) { suggestion in
                Button(suggestion) {
                    chat.draft = suggestion
                    send()
                }
                .font(.caption)
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func row(_ message: DesignChatModel.Message) -> some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 30)
                Text(message.text)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.accentColor.opacity(0.35))
                    )
            }
        case .assistant:
            VStack(alignment: .leading, spacing: 4) {
                Text(message.text)
                    .textSelection(.enabled)
                if message.changes > 0 {
                    HStack(spacing: 6) {
                        Text(message.changes == 1 ? "1 change made" : "\(message.changes) changes made")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if chat.canUndo(message, editor: model) {
                            Button("Undo") {
                                chat.undo(message, editor: model)
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .problem:
            Label(message.text, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity, minHeight: 10)
                .contentShape(Rectangle())
                .help("Drag to make the box taller. Double-click to reset.")
                .onHover { inside in
                    if inside {
                        NSCursor.resizeUpDown.push()
                    } else {
                        NSCursor.pop()
                    }
                }
                .onTapGesture(count: 2) {
                    inputLines = 1
                }
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            let start = inputDragStart ?? inputLines
                            inputDragStart = start
                            inputLines = DesignChatInput.lines(start: start, up: -Double(value.translation.height))
                        }
                        .onEnded { _ in
                            inputDragStart = nil
                        }
                )
            if !chat.attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(chat.attachments) { a in
                            VStack(spacing: 3) {
                                Image(nsImage: DesignChatAttachments.thumbnail(a))
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            chat.removeAttachment(a.id)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                        }
                                        .buttonStyle(.plain)
                                        .help("Remove")
                                    }
                                    .help(a.name)
                                Button("Put on page") {
                                    chat.addToPage(a, editor: model)
                                }
                                .font(.caption2)
                            }
                        }
                    }
                }
                if !settings.provider.seesPictures {
                    Text("\(settings.provider.title) can place this, but can't see what's in it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            TextField("Ask AI to change this design…", text: $chat.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(inputLines...max(inputLines, 5))
                .onSubmit(send)
                .focused($composerFocused)
            HStack {
                Button {
                    chooseImages()
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .help("Attach images (you can also drag them here or paste)")
                .disabled(chat.attachments.count >= DesignChatAttachments.limit)
                Button {
                    showingSettings = true
                } label: {
                    HStack(spacing: 3) {
                        Text(footer)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Image(systemName: "chevron.up.chevron.down")
                    }
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .help("Choose the AI and add your key")
                Spacer()
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .help("Send (Return)")
                .disabled(chat.busy || (chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && chat.attachments.isEmpty))
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.07))
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
        )
        .padding(8)
    }

    private func send() {
        Task { await chat.send(using: model) }
    }

    private func chooseImages() {
        let panel = NSOpenPanel()
        panel.level = .floating
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            chat.attach(panel.urls)
        }
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, url.isFileURL {
                        Task { @MainActor in
                            chat.attach([url])
                        }
                    }
                }
            } else {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data,
                       let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) {
                        let url = FileManager.default.temporaryDirectory
                            .appendingPathComponent("Dropped picture \(UUID().uuidString.prefix(4)).png")
                        if (try? png.write(to: url)) != nil {
                            Task { @MainActor in
                                chat.attach([url])
                            }
                        }
                    }
                }
            }
        }
        return !providers.isEmpty
    }

    private func pasteImage(_ event: NSEvent) -> Bool {
        guard composerFocused,
              event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              event.charactersIgnoringModifiers?.lowercased() == "v" else {
            return false
        }
        let pb = pasteboard
        let files = pb.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        let picture = pb.availableType(from: [.png, .tiff]) != nil && pb.string(forType: .string) == nil
        return (files || picture) && chat.attach(from: pb)
    }
}

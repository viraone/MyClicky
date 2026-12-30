import SwiftUI

struct DesignChatPanel: View {
    @ObservedObject var model: DesignEditorModel
    @ObservedObject var chat: DesignChatModel
    @ObservedObject var settings: DesignChatSettings
    var onClose: () -> Void
    @State private var showingSettings = false
    @State private var confirmation = ""

    init(model: DesignEditorModel, chat: DesignChatModel, onClose: @escaping () -> Void) {
        self.model = model
        self.chat = chat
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
            }
        }
        .frame(width: 300)
    }

    private var header: some View {
        HStack {
            Label("AI Chat", systemImage: "sparkles")
                .font(.headline)
            Spacer()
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
            Text("Tell me what to change. I can see this page, and each reply is one Undo step.")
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
            TextField("Ask AI to change this design…", text: $chat.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .onSubmit(send)
            HStack {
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
                .disabled(chat.busy || chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
}

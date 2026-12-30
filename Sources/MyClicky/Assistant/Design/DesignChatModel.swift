import AppKit

@MainActor
final class DesignChatModel: ObservableObject {
    static let shared = DesignChatModel()

    struct Message: Identifiable, Equatable {
        enum Role { case user, assistant, problem }
        let id = UUID()
        let role: Role
        let text: String
        var changes = 0
    }

    typealias Ask = @MainActor (_ system: String, _ userText: String, _ jpeg: Data?) async throws -> [String: Any]

    @Published private(set) var threads: [UUID: [Message]] = [:]
    @Published var draft = ""
    @Published private(set) var busy = false

    private var applied: [UUID: DesignDocument] = [:]
    let settings: DesignChatSettings
    private let ask: Ask?

    init(settings: DesignChatSettings? = nil, ask: Ask? = nil) {
        self.settings = settings ?? .shared
        self.ask = ask
    }

    func messages(for documentID: UUID) -> [Message] {
        threads[documentID] ?? []
    }

    func clear(_ documentID: UUID) {
        threads[documentID] = nil
    }

    func send(using editor: DesignEditorModel) async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        let docID = editor.document.id
        let pageID = editor.page.id
        let history = Array((threads[docID] ?? []).filter { $0.role != .problem }.suffix(8))
        append(Message(role: .user, text: text), to: docID)
        draft = ""
        busy = true
        defer { busy = false }
        do {
            var userText = ""
            if !history.isEmpty {
                userText += "Conversation so far:\n"
                userText += history.map { $0.role == .user ? "User: \($0.text)" : "You: \($0.text)" }
                    .joined(separator: "\n")
                userText += "\n\n"
            }
            userText += "The page now:\n"
            userText += DesignChatPlan.describe(editor.document, pageIndex: editor.pageIndex, selection: editor.selection)
            userText += "\n\nRequest: " + text
            let jpeg: Data? = {
                guard let image = DesignRenderer.render(
                    page: editor.page,
                    size: editor.document.size,
                    scale: min(1, 1024 / max(editor.document.width, editor.document.height)),
                    loader: editor.loader
                ) else { return nil }
                return NSBitmapImageRep(cgImage: image)
                    .representation(using: .jpeg, properties: [.compressionFactor: 0.8])
            }()
            let response: [String: Any]
            if let ask {
                response = try await ask(DesignChatPlan.systemPrompt, userText, jpeg)
            } else {
                response = try await request(DesignChatPlan.systemPrompt, userText, jpeg)
            }
            let reply = ((response["reply"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let actions = (response["actions"] as? [[String: Any]]) ?? []
            guard editor.document.id == docID else {
                append(Message(role: .problem, text: "You switched designs, so I didn't change anything."), to: docID)
                return
            }
            var count = 0
            editor.change { count = DesignChatPlan.apply(actions, to: &$0, pageID: pageID) }
            var text = reply.isEmpty ? "Done." : reply
            if !actions.isEmpty && count == 0 {
                text += " (Nothing could be changed; locked layers stay as they are.)"
            }
            let message = Message(role: .assistant, text: text, changes: count)
            if count > 0 { applied[message.id] = editor.document }
            append(message, to: docID)
        } catch {
            if let e = error as? AnthropicService.ServiceError, case .notJSON(let plain) = e {
                append(Message(role: .assistant, text: plain), to: docID)
            } else {
                append(Message(role: .problem, text: error.localizedDescription), to: docID)
            }
        }
    }

    func canUndo(_ message: Message, editor: DesignEditorModel) -> Bool {
        applied[message.id] == editor.document && editor.canUndo
    }

    func undo(_ message: Message, editor: DesignEditorModel) {
        guard canUndo(message, editor: editor) else { return }
        editor.undo()
        applied[message.id] = nil
        objectWillChange.send()
    }

    private func append(_ message: Message, to documentID: UUID) {
        threads[documentID, default: []].append(message)
    }

    private func request(_ system: String, _ userText: String, _ jpeg: Data?) async throws -> [String: Any] {
        let provider = settings.provider
        guard let key = settings.key(for: provider), !key.isEmpty else {
            throw DesignChatClient.Failure(message: "Add your \(provider.title) key first: press the button under the message box.")
        }
        let picture = settings.sendsPicture(for: provider) ? jpeg : nil
        if provider == .anthropic {
            var service = AnthropicService(apiKey: key)
            service.model = settings.model(for: provider)
            if !settings.hasSavedKey(for: provider) {
                service.workspaceID = KeychainService.anthropicWorkspaceID()
            } else {
                service.workspaceID = nil
            }
            return try await service.requestJSON(
                system: system, userText: userText, jpegImage: picture, maxTokens: 8000, timeout: 180
            )
        }
        let req = try DesignChatClient.chatRequest(
            provider: provider,
            baseURL: settings.baseURL(for: provider),
            key: key,
            model: settings.model(for: provider),
            system: system,
            userText: userText,
            jpeg: picture,
            maxTokens: 8000
        )
        let data = try await DesignChatClient.send(req, provider: provider, key: key)
        guard let text = DesignChatClient.replyText(from: data) else {
            throw DesignChatClient.Failure(message: "\(provider.title) sent an empty answer.")
        }
        if let json = AnthropicService.parseJSONObject(from: text) {
            return json
        }
        throw AnthropicService.ServiceError.notJSON(text)
    }
}

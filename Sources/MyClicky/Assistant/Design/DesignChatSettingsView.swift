import SwiftUI

struct DesignChatSettingsView: View {
    @ObservedObject var settings: DesignChatSettings
    var onSaved: (String) -> Void = { _ in }
    var onClose: () -> Void

    @State private var provider: DesignChatProvider = .anthropic
    @State private var newKey = ""
    @State private var model = ""
    @State private var address = ""
    @State private var sendPicture = true
    @State private var models: [String] = []
    @State private var status = ""
    @State private var saveProblem = ""
    @State private var working = false

    private func load(_ p: DesignChatProvider) {
        provider = p
        newKey = ""
        models = []
        status = ""
        saveProblem = ""
        model = settings.model(for: p)
        address = settings.baseURL(for: p)
        sendPicture = settings.sendsPicture(for: p)
    }

    private var keyPrompt: String {
        if settings.hasSavedKey(for: provider) { return "Saved. Type to replace" }
        if (provider == .anthropic || provider == .studio)
            && settings.key(for: provider, address: address) != nil {
            return "Using the key already on this Mac"
        }
        return "Paste your key"
    }

    private func resolvedKey() -> String? {
        let trimmed = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? settings.key(for: provider, address: address) : trimmed
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Your AI key").font(.headline)
                Spacer()
                Button { onClose() } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("Back to the chat")
            }
            .padding(8)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add your own AI key. It is kept in this Mac's keychain.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Company")
                    Picker("", selection: Binding(get: { provider }, set: { load($0) })) {
                        ForEach(DesignChatProvider.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu)
                    if let url = provider.keyPage {
                        Link("Get a key from \(provider.title)", destination: url)
                    }
                    if let note = provider.note {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("API key")
                    SecureField(keyPrompt, text: $newKey)
                        .textFieldStyle(.roundedBorder)
                    if provider == .studio {
                        Text("Address")
                        TextField("http://mac-studio:8000/v1", text: $address)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text("Model")
                    TextField(provider.defaultModel, text: $model)
                        .textFieldStyle(.roundedBorder)
                    if !models.isEmpty {
                        Menu("Pick from \(models.count) models") {
                            ForEach(models, id: \.self) { m in
                                Button(m) { model = m }
                            }
                        }
                    }
                    HStack {
                        Button("Load models") { loadModels() }
                            .disabled(working)
                        Button("Test") { testKey() }
                        .disabled(working)
                        if working { ProgressView().controlSize(.small) }
                    }
                    if !status.isEmpty {
                        Text(status).font(.caption).textSelection(.enabled)
                    }
                    Toggle("Send a picture of the page to \(provider.title)", isOn: $sendPicture)
                        .toggleStyle(.checkbox).disabled(!provider.seesPictures)
                    if !provider.seesPictures {
                        Text("\(provider.title) cannot see pictures; it reads the list of layers.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if provider == .studio {
                        Text("Your requests go only to the address above.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("The key is sent only to \(provider.title). Each message sends your request and the page's layers (and its picture, if ticked). \(provider.title) bills you for what the AI uses, so use a key with a spending limit.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !saveProblem.isEmpty {
                        Label(saveProblem, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    HStack {
                        if settings.hasSavedKey(for: provider) {
                            Button("Remove key") {
                                settings.removeKey(for: provider)
                                status = "Key removed."
                            }
                        }
                        Spacer()
                        Button("Save") {
                            saveProblem = ""
                            let stored = settings.save(provider: provider, newKey: newKey, model: model,
                                          address: address, sendPicture: sendPicture)
                            let result = settings.confirmation(keyStored: stored)
                            if stored { newKey = "" }
                            if result.ok {
                                onSaved(result.text)
                                onClose()
                            } else {
                                saveProblem = result.text
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(10)
            }
        }
        .onAppear { load(settings.provider) }
    }

    private func loadModels() {
        guard let key = resolvedKey() else { status = "Add the key first."; return }
        let p = provider
        let base = p == .studio ? address : p.baseURL
        working = true
        Task { @MainActor in
            do {
                let data = try await DesignChatClient.send(
                    try DesignChatClient.modelsRequest(provider: p, baseURL: base, key: key),
                    provider: p, key: key)
                models = DesignChatClient.modelIDs(from: data)
                status = models.isEmpty ? "\(p.title) listed no models for this key." : ""
            } catch {
                status = error.localizedDescription
            }
            working = false
        }
    }

    private func testKey() {
        guard let key = resolvedKey() else { status = "Add the key first."; return }
        let p = provider
        let base = p == .studio ? address : p.baseURL
        let trimmed = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let chosen = model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? p.defaultModel : model.trimmingCharacters(in: .whitespacesAndNewlines)
        working = true
        Task { @MainActor in
            do {
                if p == .anthropic {
                    var service = AnthropicService(apiKey: key)
                    service.model = chosen
                    service.workspaceID = (trimmed.isEmpty && !settings.hasSavedKey(for: p))
                        ? KeychainService.anthropicWorkspaceID() : nil
                    _ = try await service.requestJSON(
                        system: "Reply with exactly {\"ok\":true}",
                        userText: "ok?", maxTokens: 2000, timeout: 60)
                } else {
                    _ = try await DesignChatClient.send(
                        try DesignChatClient.chatRequest(
                            provider: p, baseURL: base, key: key, model: chosen,
                            system: "Reply with the single word OK.",
                            userText: "ok?", jpeg: nil, maxTokens: 200),
                        provider: p, key: key)
                }
                status = "It works."
            } catch {
                status = error.localizedDescription
            }
            working = false
        }
    }
}

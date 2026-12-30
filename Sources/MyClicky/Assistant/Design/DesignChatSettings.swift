import Foundation

/// Where keys are kept. Tests pass their own so the real keychain is never read.
struct DesignKeyStore {
    var read: (String) -> String?
    var save: (String, String) -> Bool
    var delete: (String) -> Void
    var studioKeyFile: () -> String?

    static let real = DesignKeyStore(
        read: { account in KeychainService.read(account: account) },
        save: { account, value in KeychainService.save(account: account, value: value) },
        delete: { account in KeychainService.delete(account: account) },
        studioKeyFile: {
            let path = NSString(string: "~/.config/omlx-studio/api_key").expandingTildeInPath
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    )
}

@MainActor
final class DesignChatSettings: ObservableObject {
    static let shared = DesignChatSettings()

    @Published private(set) var provider: DesignChatProvider

    private let defaults: UserDefaults
    private let keys: DesignKeyStore

    init(defaults: UserDefaults = .standard, keys: DesignKeyStore = .real) {
        self.defaults = defaults
        self.keys = keys
        let raw = defaults.string(forKey: "designChatProvider") ?? ""
        // Until one is picked: your own Studio when this Mac has its key, else Claude.
        self.provider = DesignChatProvider(rawValue: raw) ?? (keys.studioKeyFile() == nil ? .anthropic : .studio)
    }

    func model(for p: DesignChatProvider) -> String {
        let saved = defaults.string(forKey: "designChatModel.\(p.id)")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? p.defaultModel : saved
    }

    func baseURL(for p: DesignChatProvider) -> String {
        guard p == .studio else { return p.baseURL }
        let saved = defaults.string(forKey: "designChatStudioAddress")?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? p.baseURL : saved
    }

    func sendsPicture(for p: DesignChatProvider) -> Bool {
        guard p.seesPictures else { return false }
        let key = "designChatPicture.\(p.id)"
        guard defaults.object(forKey: key) != nil else { return true }
        return defaults.bool(forKey: key)
    }

    func key(for p: DesignChatProvider, address: String? = nil) -> String? {
        let account = "design-ai-\(p.id)"
        if let saved = keys.read(account), !saved.isEmpty { return saved }
        switch p {
        case .anthropic:
            return keys.read("anthropic")
        case .studio:
            let host = URL(string: address ?? baseURL(for: .studio))?.host ?? ""
            let local = host == "mac-studio" || host == "localhost" || host == "127.0.0.1"
                || host.hasSuffix(".local")
            return local ? keys.studioKeyFile() : nil
        default:
            return nil
        }
    }

    func hasSavedKey(for p: DesignChatProvider) -> Bool {
        keys.read("design-ai-\(p.id)") != nil
    }

    @discardableResult
    func save(provider: DesignChatProvider, newKey: String, model: String,
              address: String, sendPicture: Bool) -> Bool {
        self.provider = provider
        defaults.set(provider.rawValue, forKey: "designChatProvider")
        let trimmedKey = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            if !keys.save("design-ai-\(provider.id)", trimmedKey) {
                return false
            }
        }
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelKey = "designChatModel.\(provider.id)"
        if trimmedModel.isEmpty { defaults.removeObject(forKey: modelKey) }
        else { defaults.set(trimmedModel, forKey: modelKey) }
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedAddress.isEmpty { defaults.removeObject(forKey: "designChatStudioAddress") }
        else { defaults.set(trimmedAddress, forKey: "designChatStudioAddress") }
        defaults.set(sendPicture, forKey: "designChatPicture.\(provider.id)")
        objectWillChange.send()
        return true
    }

    /// What to tell the person after Save.
    func confirmation(keyStored: Bool) -> (text: String, ok: Bool) {
        if !keyStored {
            return ("The key could not be saved to the keychain. Try again.", false)
        }
        if key(for: provider) == nil {
            return ("Saved, but \(provider.title) has no key yet. Paste it above and press Save.", false)
        }
        return ("Saved. The chat now uses \(provider.title) (\(model(for: provider))).", true)
    }

    func removeKey(for p: DesignChatProvider) {
        keys.delete("design-ai-\(p.id)")
        objectWillChange.send()
    }
}

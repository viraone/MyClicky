import XCTest
@testable import MyClicky

@MainActor
final class DesignChatProviderTests: XCTestCase {

    /// One emptied suite, so test runs do not pile up preference files.
    private func freshDefaults() -> UserDefaults {
        let name = "DesignChatProviderTests"
        UserDefaults().removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }

    func testStartsOnClaudeWithoutAStudioKey() {
        let keys = DesignKeyStore(read: { _ in nil }, save: { _, _ in true }, delete: { _ in }, studioKeyFile: { nil })
        XCTAssertEqual(DesignChatSettings(defaults: freshDefaults(), keys: keys).provider, .anthropic)
    }

    func testDefaults() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { "filekey" }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertEqual(settings.provider, DesignChatProvider.studio)
        XCTAssertEqual(settings.model(for: .studio), "Qwen4-35B-A3B-MLX-8bit")
        XCTAssertTrue(settings.sendsPicture(for: .openai))
        XCTAssertFalse(settings.sendsPicture(for: .deepseek))
    }

    func testKeySaveAndRemove() {
        var stored: [String: String] = ["anthropic": "main"]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { "filekey" }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertEqual(settings.key(for: .anthropic), "main")
        settings.save(provider: .anthropic, newKey: "mine", model: "", address: "", sendPicture: true)
        XCTAssertEqual(settings.key(for: .anthropic), "mine")
        XCTAssertEqual(stored["anthropic"], "main")
        settings.removeKey(for: .anthropic)
        XCTAssertEqual(settings.key(for: .anthropic), "main")
    }

    func testKeyLookup() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { "filekey" }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertEqual(settings.key(for: .studio), "filekey")
        XCTAssertNil(settings.key(for: .studio, address: "https://example.com/v1"))
        XCTAssertNil(settings.key(for: .openai))
    }

    func testSaveEmptyKeyKeepsExisting() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { "filekey" }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        settings.save(provider: .openai, newKey: "abc", model: "", address: "", sendPicture: true)
        settings.save(provider: .openai, newKey: "", model: "", address: "", sendPicture: true)
        XCTAssertEqual(settings.key(for: .openai), "abc")
    }

    func testSaveReturnsTrueAndConfirmation() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { nil }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertTrue(settings.save(provider: .openai, newKey: "abc", model: "", address: "", sendPicture: true))
        let result = settings.confirmation(keyStored: true)
        XCTAssertEqual(result.text, "Saved. The chat now uses OpenAI (gpt-4o-mini).")
        XCTAssertTrue(result.ok)
    }

    func testSaveReturnsFalseWhenKeychainFails() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { _, _ in false },
            delete: { stored[$0] = nil },
            studioKeyFile: { nil }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertFalse(settings.save(provider: .openai, newKey: "abc", model: "", address: "", sendPicture: true))
        XCTAssertFalse(settings.confirmation(keyStored: false).ok)
    }

    func testConfirmationWhenNoKeyStored() {
        var stored: [String: String] = [:]
        let keys = DesignKeyStore(
            read: { stored[$0] },
            save: { stored[$0] = $1; return true },
            delete: { stored[$0] = nil },
            studioKeyFile: { nil }
        )
        let settings = DesignChatSettings(
            defaults: freshDefaults(),
            keys: keys
        )
        XCTAssertTrue(settings.save(provider: .deepseek, newKey: "", model: "", address: "", sendPicture: true))
        let result = settings.confirmation(keyStored: true)
        XCTAssertEqual(result.text, "Saved, but DeepSeek has no key yet. Paste it above and press Save.")
        XCTAssertFalse(result.ok)
    }

    func testChatRequestOpenAI() throws {
        let request = try DesignChatClient.chatRequest(
            provider: .openai,
            baseURL: "https://api.openai.com/v1",
            key: "k",
            model: "gpt-4o-mini",
            system: "sys",
            userText: "hello",
            jpeg: nil,
            maxTokens: 100
        )
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer k")
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertNotNil(json["max_completion_tokens"])
        XCTAssertNil(json["max_tokens"])
    }

    func testChatRequestStudioWithJpeg() throws {
        let request = try DesignChatClient.chatRequest(
            provider: .studio,
            baseURL: "http://mac-studio:8000/v1",
            key: "k",
            model: "Qwen4-35B-A3B-MLX-8bit",
            system: "sys",
            userText: "hello",
            jpeg: Data([1, 2, 3]),
            maxTokens: 100
        )
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let kwargs = try XCTUnwrap(json["chat_template_kwargs"] as? [String: Any])
        XCTAssertEqual(kwargs["enable_thinking"] as? Bool, false)
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        let userMessage = try XCTUnwrap(messages.last)
        let content = try XCTUnwrap(userMessage["content"] as? [[String: Any]])
        XCTAssertEqual(content.count, 2)
    }

    func testChatRequestDeepSeekDisablesThinking() throws {
        let request = try DesignChatClient.chatRequest(
            provider: .deepseek,
            baseURL: "https://api.deepseek.com",
            key: "k",
            model: "deepseek-chat",
            system: "sys",
            userText: "hello",
            jpeg: nil,
            maxTokens: 100
        )
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let thinking = try XCTUnwrap(json["thinking"] as? [String: String])
        XCTAssertEqual(thinking, ["type": "disabled"])
    }

    func testEmptyAnswerWhenLengthExceeded() {
        let data = Data(#"{"choices":[{"finish_reason":"length","message":{"content":""}}]}"#.utf8)
        let message = DesignChatClient.emptyAnswer(provider: .deepseek, data: data)
        XCTAssertTrue(message.contains("ran out of room"))
    }

    func testEmptyAnswerWhenStopped() {
        let data = Data(#"{"choices":[{"finish_reason":"stop","message":{"content":""}}]}"#.utf8)
        let message = DesignChatClient.emptyAnswer(provider: .deepseek, data: data)
        XCTAssertTrue(message.contains("empty answer"))
    }

    func testReplyTextStripsThinkBlock() {
        let content = "<" + "think" + ">x{y}</" + "think" + ">\n{\"reply\":\"ok\"}"
        let response: [String: Any] = [
            "choices": [["message": ["content": content]]]
        ]
        let data = try! JSONSerialization.data(withJSONObject: response)
        let result = DesignChatClient.replyText(from: data)
        XCTAssertEqual(result, "{\"reply\":\"ok\"}")
    }

    func testModelIDs() {
        let json: [String: Any] = [
            "data": [
                ["id": "models/b"],
                ["id": "a"]
            ]
        ]
        let data = try! JSONSerialization.data(withJSONObject: json)
        let ids = DesignChatClient.modelIDs(from: data)
        XCTAssertEqual(ids, ["a", "b"])
    }

    func testFailureMessage() {
        let json: [String: Any] = [
            "error": ["message": "bad key sk-1"]
        ]
        let data = try! JSONSerialization.data(withJSONObject: json)
        let failure = DesignChatClient.failure(
            provider: .openai,
            status: 401,
            data: data,
            key: "sk-1"
        )
        XCTAssertEqual(failure.message, "OpenAI did not accept the key. bad key ***")
    }
}

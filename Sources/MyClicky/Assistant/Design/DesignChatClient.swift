import Foundation

enum DesignChatClient {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static let encoder = JSONEncoder()
    private static func parse(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func endpoint(_ baseURL: String, _ path: String) throws -> URL {
        var base = baseURL
        while base.hasSuffix("/") { base.removeLast() }
        guard
            let url = URL(string: base + path),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            url.host != nil, url.host != ""
        else { throw Failure(message: "That address does not look right.") }
        return url
    }

    private static func body(_ object: [String: Any]) throws -> Data {
        guard JSONSerialization.isValidJSONObject(object) else {
            throw Failure(message: "Could not prepare the request.")
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private static func userContent(_ userText: String, _ jpeg: Data?, _ extraJpegs: [Data]) -> Any {
        guard jpeg == nil, extraJpegs.isEmpty else {
            var parts: [[String: Any]] = [["type": "text", "text": userText]]
            if let jpeg {
                parts.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + jpeg.base64EncodedString()]])
            }
            for data in extraJpegs {
                parts.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + data.base64EncodedString()]])
            }
            return parts
        }
        return userText
    }

    private static func tokenLimitKey(_ provider: DesignChatProvider) -> String {
        provider == .openai ? "max_completion_tokens" : "max_tokens"
    }

    private static func extraSettings(_ provider: DesignChatProvider) -> [String: Any] {
        switch provider {
        case .qwen: return ["enable_thinking": false]
        case .studio: return ["chat_template_kwargs": ["enable_thinking": false]]
        case .deepseek: return ["thinking": ["type": "disabled"]]
        default: return [:]
        }
    }

    static func chatRequest(
        provider: DesignChatProvider,
        baseURL: String,
        key: String,
        model: String,
        system: String,
        userText: String,
        jpeg: Data?,
        extraJpegs: [Data] = [],
        maxTokens: Int
    ) throws -> URLRequest {
        var request = URLRequest(url: try endpoint(baseURL, "/chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        var payload: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": userContent(userText, jpeg, extraJpegs)],
            ],
            tokenLimitKey(provider): maxTokens,
        ]
        for (key, value) in extraSettings(provider) { payload[key] = value }
        request.httpBody = try body(payload)
        return request
    }

    static func modelsRequest(provider: DesignChatProvider, baseURL: String, key: String) throws -> URLRequest {
        let url = try endpoint(baseURL, "/models")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        if provider == .anthropic {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.queryItems = [URLQueryItem(name: "limit", value: "100")]
            guard let newURL = components?.url else {
                throw Failure(message: "That address does not look right.")
            }
            request.url = newURL
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    static func replyText(from data: Data) -> String? {
        guard
            let object = parse(data),
            let choices = object["choices"] as? [[String: Any]],
            let first = choices.first,
            let message = first["message"] as? [String: Any],
            let content = message["content"] as? String
        else { return nil }
        let cleaned = content.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    /// What to say when a reply has no words in it.
    static func emptyAnswer(provider: DesignChatProvider, data: Data) -> String {
        let choice = (parse(data)?["choices"] as? [[String: Any]])?.first
        if choice?["finish_reason"] as? String == "length" {
            return "\(provider.title) ran out of room before it answered. Ask for a smaller change and try again."
        }
        return "\(provider.title) sent an empty answer. Press send again to retry."
    }

    static func modelIDs(from data: Data) -> [String] {
        guard
            let object = parse(data),
            let models = object["data"] as? [[String: Any]]
        else { return [] }
        let ids = models.compactMap { $0["id"] as? String }.map { model -> String in
            model.hasPrefix("models/") ? String(model.dropFirst("models/".count)) : model
        }
        return ids.sorted()
    }

    static func failure(provider: DesignChatProvider, status: Int, data: Data, key: String) -> Failure {
        let title = provider.title
        let base: String
        switch status {
        case 401, 403: base = "\(title) did not accept the key."
        case 402: base = "The \(title) account is out of credit."
        case 404: base = "\(title) does not know that model."
        case 429: base = "\(title) says too many requests, or the account is out of credit."
        default: base = "\(title) answered with an error (\(status))."
        }
        var message = base
        if let object = parse(data) {
            let detail = object["error"] as? [String: Any]
            let messageText = (detail?["message"] as? String) ?? (object["message"] as? String)
            if let messageText {
                message += " " + String(messageText.prefix(200))
            }
        }
        if !key.isEmpty {
            message = message.replacingOccurrences(of: key, with: "***")
        }
        return Failure(message: message)
    }

    static func send(_ request: URLRequest, provider: DesignChatProvider, key: String) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw Failure(message: "Could not reach \(provider.title): \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw failure(provider: provider, status: status, data: data, key: key)
        }
        return data
    }
}

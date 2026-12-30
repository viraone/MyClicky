import Foundation

enum DesignAI {
    struct MissingKey: LocalizedError {
        var errorDescription: String? { "Add your Anthropic API key in Peeky's settings first." }
    }

    static func transform(_ text: String, instruction: String) async throws -> String {
        guard let key = KeychainService.anthropicAPIKey(), !key.isEmpty else {
            throw MissingKey()
        }
        var service = AnthropicService(apiKey: key)
        service.workspaceID = KeychainService.anthropicWorkspaceID()
        return try await service.transformText(text, instruction: instruction)
    }
}

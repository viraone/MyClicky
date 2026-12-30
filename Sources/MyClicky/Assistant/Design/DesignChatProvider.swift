import Foundation

enum DesignChatProvider: String, CaseIterable, Identifiable, Sendable {
    case openrouter, openai, anthropic, gemini, deepseek, qwen, studio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openrouter: return "OpenRouter"
        case .openai: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .gemini: return "Google Gemini"
        case .deepseek: return "DeepSeek"
        case .qwen: return "Qwen"
        case .studio: return "Mac Studio"
        }
    }

    var baseURL: String {
        switch self {
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .openai: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .deepseek: return "https://api.deepseek.com"
        case .qwen: return "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
        case .studio: return "http://mac-studio:8000/v1"
        }
    }

    var keyPage: URL? {
        switch self {
        case .openrouter: return URL(string: "https://openrouter.ai/keys")
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .deepseek: return URL(string: "https://platform.deepseek.com/api_keys")
        case .qwen: return URL(string: "https://modelstudio.console.alibabacloud.com/model/settings/api-key")
        case .studio: return nil
        }
    }

    var defaultModel: String {
        switch self {
        case .openrouter: return "openrouter/auto"
        case .openai: return "gpt-4o-mini"
        case .anthropic: return "claude-sonnet-5-6"
        case .gemini: return "gemini-3.5-flash-lite"
        case .deepseek: return "deepseek-flash"
        case .qwen: return "qwen3.7-plus"
        case .studio: return "Qwen4-35B-A3B-MLX-8bit"
        }
    }

    var note: String? {
        switch self {
        case .openrouter: return "One key, hundreds of models. You can change the model any time."
        case .qwen: return "Use a key from Alibaba Cloud's Singapore (international) region."
        case .studio: return "Your own Mac Studio. Nothing leaves your network and there is no bill."
        case .openai, .anthropic, .gemini, .deepseek: return nil
        }
    }

    var seesPictures: Bool { self != .deepseek }
}

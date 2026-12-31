import SwiftUI
import AppKit

@MainActor
enum CaptureTalkAI {
    static func ask(system: String, userText: String, jpeg: Data?, settings: DesignChatSettings) async throws -> [String: Any] {
        let provider = settings.provider
        guard let key = settings.key(for: provider), !key.isEmpty else {
            throw DesignChatClient.Failure(message: "Add your \(provider.title) key first, under AI Chat in Design.")
        }
        let page = settings.sendsPicture(for: provider) ? jpeg : nil
        if provider == .anthropic {
            var service = AnthropicService(apiKey: key)
            service.model = settings.model(for: provider)
            if !settings.hasSavedKey(for: provider) {
                service.workspaceID = KeychainService.anthropicWorkspaceID()
            } else {
                service.workspaceID = nil
            }
            return try await service.requestJSON(
                system: system, userText: userText, jpegImage: page, extraImages: [], maxTokens: 4000, timeout: 180
            )
        }
        let req = try DesignChatClient.chatRequest(
            provider: provider,
            baseURL: settings.baseURL(for: provider),
            key: key,
            model: settings.model(for: provider),
            system: system,
            userText: userText,
            jpeg: page,
            extraJpegs: [],
            maxTokens: 4000
        )
        let data = try await DesignChatClient.send(req, provider: provider, key: key)
        guard let text = DesignChatClient.replyText(from: data) else {
            throw DesignChatClient.Failure(message: DesignChatClient.emptyAnswer(provider: provider, data: data))
        }
        if let json = AnthropicService.parseJSONObject(from: text) {
            return json
        }
        throw AnthropicService.ServiceError.notJSON(text)
    }
}

/// "Arrow on the Save button, blur my email": typed or spoken, turned into markup.
struct CaptureTalkBar: View {
    let image: () -> CGImage?
    let onApply: ([String: Any], [CaptureTextLine]) -> Int

    @StateObject private var settings = DesignChatSettings()
    @State private var instruction = ""
    @State private var status: String?
    @State private var busy = false
    @State private var listening = false
    @State private var speech: SpeechService?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button(action: toggleListening) {
                    Image(systemName: listening ? "stop.circle.fill" : "mic")
                }
                .buttonStyle(.plain)
                .foregroundStyle(listening ? .red : .white.opacity(0.85))
                .help("Say what to mark, then press again")
                .disabled(busy)

                TextField("Say what to mark, e.g. arrow on Save, blur my email", text: $instruction)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { run() }

                Button("Do it") { run() }
                    .disabled(busy || instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Text(status ?? "Sends the words in this picture to \(settings.provider.title).")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
        }
        .onDisappear {
            speech?.stop()
            speech = nil
            listening = false
        }
    }

    private func toggleListening() {
        if listening {
            listening = false
            let current = speech
            speech = nil
            Task {
                let said = await current?.finish() ?? ""
                if !said.isEmpty {
                    instruction = said
                    run()
                } else {
                    status = "Didn't catch that."
                }
            }
        } else {
            Task {
                guard await SpeechService.requestPermissions() else {
                    status = "Allow the microphone and speech recognition in System Settings."
                    return
                }
                let service = SpeechService()
                service.onPartial = { instruction = $0 }
                do {
                    try service.start()
                    speech = service
                    listening = true
                    status = "Listening…"
                } catch {
                    status = error.localizedDescription
                }
            }
        }
    }

    private func run() {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy, let picture = image() else { return }
        busy = true
        status = "Looking…"
        Task {
            defer { busy = false }
            let lines = await CaptureTalkPlan.lines(in: picture)
            let jpeg = settings.sendsPicture(for: settings.provider) ? Self.jpeg(picture) : nil
            do {
                let json = try await CaptureTalkAI.ask(
                    system: CaptureTalkPlan.systemPrompt,
                    userText: CaptureTalkPlan.userText(instruction: text, lines: lines),
                    jpeg: jpeg,
                    settings: settings
                )
                let added = onApply(json, lines)
                let reply = (json["reply"] as? String) ?? ""
                status = added > 0
                    ? "Added \(added). \(reply) Undo takes it back."
                    : (reply.isEmpty ? "Couldn't find that on the picture." : reply)
                if added > 0 { instruction = "" }
            } catch let failure as DesignChatClient.Failure {
                status = failure.message
            } catch {
                status = error.localizedDescription
            }
        }
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        let scale = min(1, 1600.0 / Double(max(image.width, image.height)))
        let width = Int(CGFloat(image.width) * scale)
        let height = Int(CGFloat(image.height) * scale)
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaled)
            .representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}

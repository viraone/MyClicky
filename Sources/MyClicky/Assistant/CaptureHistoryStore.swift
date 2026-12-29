import Foundation
import OSLog

struct CaptureHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var filePath: String
    var fileName: String
    var kindRaw: String
    var date: Date
    var ocrText: String

    init(id: UUID = UUID(), filePath: String, fileName: String, kind: AssistantState.AttachmentKind, date: Date = Date(), ocrText: String = "") {
        self.id = id
        self.filePath = filePath
        self.fileName = fileName
        self.kindRaw = CaptureHistoryEntry.kindRaw(for: kind)
        self.date = date
        self.ocrText = ocrText
    }

    var url: URL {
        URL(fileURLWithPath: filePath)
    }

    var attachmentKind: AssistantState.AttachmentKind {
        switch kindRaw {
        case "image":
            return .image
        case "file":
            return .file
        default:
            return .capture
        }
    }

    static func kindRaw(for kind: AssistantState.AttachmentKind) -> String {
        switch kind {
        case .capture:
            return "capture"
        case .image:
            return "image"
        case .file:
            return "file"
        }
    }
}

@MainActor
final class CaptureHistoryOCRTracker {
    private var generations: [String: Int] = [:]

    @discardableResult
    func begin(for filePath: String) -> Int {
        let next = (generations[filePath] ?? 0) + 1
        generations[filePath] = next
        return next
    }

    func isCurrent(_ generation: Int, for filePath: String) -> Bool {
        generations[filePath] == generation
    }
}

enum CaptureHistoryStore {
    static let limit = 200

    static var defaultFileURL: URL {
        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupportURL.appendingPathComponent("MyClicky").appendingPathComponent("capture-history.json")
    }

    static func load(from fileURL: URL = defaultFileURL) -> [CaptureHistoryEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([CaptureHistoryEntry].self, from: data)
        } catch {
            return []
        }
    }

    static func save(_ entries: [CaptureHistoryEntry], to fileURL: URL = defaultFileURL) {
        let parentDir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        
        do {
            let data = try encoder.encode(Array(entries.prefix(limit)))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Handle error silently or log
        }
    }

    static func upsert(_ entry: CaptureHistoryEntry, into entries: inout [CaptureHistoryEntry]) {
        entries.removeAll { $0.filePath == entry.filePath }
        entries.insert(entry, at: 0)
        if entries.count > limit {
            entries.removeLast(entries.count - limit)
        }
    }

    static func filter(_ entries: [CaptureHistoryEntry], query: String) -> [CaptureHistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return entries
        }
        return entries.filter {
            $0.fileName.localizedCaseInsensitiveContains(trimmed) ||
            $0.ocrText.localizedCaseInsensitiveContains(trimmed) ||
            $0.filePath.localizedCaseInsensitiveContains(trimmed)
        }
    }

    static func updateOCR(_ text: String, for filePath: String, in entries: inout [CaptureHistoryEntry], to fileURL: URL = defaultFileURL) {
        guard let idx = entries.firstIndex(where: { $0.filePath == filePath }) else { return }
        entries[idx].ocrText = text
        save(entries, to: fileURL)
    }

    @MainActor
    @discardableResult
    static func applyOCRResult(_ text: String, for filePath: String, generation: Int, tracker: CaptureHistoryOCRTracker, in entries: inout [CaptureHistoryEntry], to fileURL: URL = defaultFileURL) -> Bool {
        guard tracker.isCurrent(generation, for: filePath) else { return false }
        updateOCR(text, for: filePath, in: &entries, to: fileURL)
        return true
    }
}

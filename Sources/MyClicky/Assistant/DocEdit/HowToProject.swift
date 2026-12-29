import Foundation

/// One part of a how-to video project, as the editor sees it.
struct HowToStep: Equatable {
    let id: String
    let kind: String
    var caption: String
    var tip: String
    var subtitle: String
    var headline: String
    var spoken: String
    var start: Double?
    var end: Double?
}

/// The text a how-to part can be edited through.
enum HowToField: String, CaseIterable {
    case spoken
    case caption
    case tip
    case subtitle
    case headline
}

/// A folder holding one how-to video project: howto.json, storyboard.json,
/// timeline.json, script.json, documentary.mp4 and the rendered films. Edits
/// are backed up once into `.edit-backup` before anything is changed, so the
/// whole film can be put back.
final class HowToProject {
    static let backupFolderName = ".edit-backup"

    let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    private var howToURL: URL { folder.appendingPathComponent("howto.json") }
    private var timelineURL: URL { folder.appendingPathComponent("timeline.json") }
    private var scriptURL: URL { folder.appendingPathComponent("script.json") }
    private var movieURL: URL { folder.appendingPathComponent("documentary.mp4") }
    private var workURL: URL { folder.appendingPathComponent("work", isDirectory: true) }
    private var backupURL: URL { folder.appendingPathComponent(Self.backupFolderName, isDirectory: true) }
    private var dirtyURL: URL { backupURL.appendingPathComponent("dirty") }

    /// The storyboard file named by howto.json, or storyboard.json when
    /// howto.json does not say.
    var storyboardURL: URL {
        guard let data = try? Data(contentsOf: howToURL),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any],
              let name = root["storyboard"] as? String,
              !name.isEmpty else {
            return folder.appendingPathComponent("storyboard.json")
        }
        return folder.appendingPathComponent(name)
    }

    static func isHowTo(folder: URL) -> Bool {
        let url = folder.appendingPathComponent("howto.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any],
              let kind = root["kind"] as? String else {
            return false
        }
        return kind == "howto"
    }

    var hasBackup: Bool {
        FileManager.default.fileExists(atPath: backupURL.path)
    }

    var isDirty: Bool {
        FileManager.default.fileExists(atPath: dirtyURL.path)
    }

    func outputName() throws -> String {
        let root = try loadStoryboard()
        guard let name = root["name"] as? String, !name.isEmpty else {
            throw DocEditError.badScript("it has no name")
        }
        return name
    }

    func title() throws -> String {
        let root = try loadStoryboard()
        let part = root["title"] as? [String: Any] ?? [:]
        return part["caption"] as? String ?? ""
    }

    func steps() throws -> [HowToStep] {
        let root = try loadStoryboard()
        let times = timelineTimes()

        func timesFor(_ id: String) -> (start: Double?, end: Double?) {
            if let time = times[id] {
                return time
            }
            return (start: nil, end: nil)
        }

        var parts: [HowToStep] = []

        let titlePart = root["title"] as? [String: Any] ?? [:]
        let titleTime = timesFor("title")
        parts.append(HowToStep(
            id: "title",
            kind: "title",
            caption: titlePart["caption"] as? String ?? "",
            tip: "",
            subtitle: titlePart["subtitle"] as? String ?? "",
            headline: "",
            spoken: titlePart["spoken"] as? String ?? "",
            start: titleTime.start,
            end: titleTime.end
        ))

        let rawSteps = root["steps"] as? [[String: Any]] ?? []
        for (offset, raw) in rawSteps.enumerated() {
            let id = "step\(offset + 1)"
            let time = timesFor(id)
            parts.append(HowToStep(
                id: id,
                kind: "step",
                caption: raw["caption"] as? String ?? "",
                tip: raw["tip"] as? String ?? "",
                subtitle: "",
                headline: "",
                spoken: raw["spoken"] as? String ?? "",
                start: time.start,
                end: time.end
            ))
        }

        let endPart = root["end"] as? [String: Any] ?? [:]
        let endTime = timesFor("end")
        parts.append(HowToStep(
            id: "end",
            kind: "end",
            caption: endPart["caption"] as? String ?? "",
            tip: "",
            subtitle: "",
            headline: endPart["headline"] as? String ?? "",
            spoken: endPart["spoken"] as? String ?? "",
            start: endTime.start,
            end: endTime.end
        ))

        return parts
    }

    func describe() throws -> String {
        let filmTitle = try title()
        let allParts = try steps()

        var lines: [String] = []
        if let latestEnd = allParts.compactMap({ $0.end }).max() {
            lines.append("Film: \"\(filmTitle)\", \(allParts.count) parts, \(DocEditProject.formatTime(latestEnd)) long.")
        } else {
            lines.append("Film: \"\(filmTitle)\", \(allParts.count) parts, unknown length.")
        }
        lines.append("This video is built from a storyboard. The narrator reads only the \"spoken\" text. The \"caption\" and \"tip\" are the text people read on screen.")
        lines.append("Parts (times are where each one plays in the video right now):")

        for (index, part) in allParts.enumerated() {
            var line = "\(index + 1). id=\(part.id)"
            if let start = part.start, let end = part.end {
                line += " \(DocEditProject.formatTime(start))-\(DocEditProject.formatTime(end))"
            }
            lines.append(line)
            if !part.caption.isEmpty {
                lines.append("   caption: \"\(part.caption)\"")
            }
            if !part.subtitle.isEmpty {
                lines.append("   subtitle: \"\(part.subtitle)\"")
            }
            if !part.headline.isEmpty {
                lines.append("   headline: \"\(part.headline)\"")
            }
            if !part.tip.isEmpty {
                lines.append("   tip: \"\(part.tip)\"")
            }
            lines.append("   spoken: \"\(part.spoken)\"")
        }

        if isDirty {
            lines.append("Edited but not rendered yet. Call render when all edits are done.")
        }
        return lines.joined(separator: "\n")
    }

    func setText(stepID: String, field: HowToField, text: String) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var root = try loadStoryboard()
        let rawSteps = root["steps"] as? [[String: Any]] ?? []

        enum Target {
            case title
            case step(Int)
            case end
        }

        let target: Target
        if stepID == "title" {
            target = .title
        } else if stepID == "end" {
            target = .end
        } else if stepID.hasPrefix("step"),
                  let number = Int(stepID.dropFirst(4)),
                  stepID == "step\(number)",
                  number >= 1,
                  number <= rawSteps.count {
            target = .step(number)
        } else {
            throw DocEditError.unknownScene(stepID)
        }

        switch target {
        case .title:
            if field == .tip {
                throw DocEditError.refused("The \(stepID) part has no tip.")
            }
            if field == .headline {
                throw DocEditError.refused("The \(stepID) part has no headline.")
            }
        case .step:
            if field == .subtitle {
                throw DocEditError.refused("The \(stepID) part has no subtitle.")
            }
            if field == .headline {
                throw DocEditError.refused("The \(stepID) part has no headline.")
            }
        case .end:
            if field == .tip {
                throw DocEditError.refused("The \(stepID) part has no tip.")
            }
            if field == .subtitle {
                throw DocEditError.refused("The \(stepID) part has no subtitle.")
            }
        }

        if field != .tip && trimmed.isEmpty {
            throw DocEditError.refused("\(field.rawValue) cannot be empty.")
        }

        try snapshotIfNeeded()

        switch target {
        case .title:
            var part = root["title"] as? [String: Any] ?? [:]
            part[field.rawValue] = trimmed
            root["title"] = part
        case .step(let number):
            var allSteps = rawSteps
            var part = allSteps[number - 1]
            if field == .tip && trimmed.isEmpty {
                part.removeValue(forKey: "tip")
            } else {
                part[field.rawValue] = trimmed
            }
            allSteps[number - 1] = part
            root["steps"] = allSteps
        case .end:
            var part = root["end"] as? [String: Any] ?? [:]
            part[field.rawValue] = trimmed
            root["end"] = part
        }

        let data = try JSONSerialization.data(
            withJSONObject: root,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try data.write(to: storyboardURL, options: .atomic)
        try markDirty()
    }

    func publishRender() throws {
        let name = try outputName()
        let allParts = try steps()
        let fm = FileManager.default

        let narratedURL = folder.appendingPathComponent("\(name)-narrated.mp4")
        guard fm.fileExists(atPath: narratedURL.path) else {
            throw DocEditError.refused("The render did not produce \(name)-narrated.mp4.")
        }

        if fm.fileExists(atPath: movieURL.path) {
            try fm.removeItem(at: movieURL)
        }
        try fm.moveItem(at: narratedURL, to: movieURL)

        let plainURL = folder.appendingPathComponent("\(name).mp4")
        if fm.fileExists(atPath: plainURL.path) {
            try fm.removeItem(at: plainURL)
        }
        if fm.fileExists(atPath: workURL.path) {
            try fm.removeItem(at: workURL)
        }

        var scenes: [[String: Any]] = []
        for part in allParts {
            let heading = part.kind == "end" ? part.headline : part.caption
            scenes.append([
                "id": part.id,
                "kind": part.kind,
                "heading": heading,
                "narration": part.spoken,
            ])
        }

        let titlePart = allParts.first { $0.kind == "title" }
        let script: [String: Any] = [
            "title": titlePart?.caption ?? "",
            "subtitle": titlePart?.subtitle ?? "",
            "scenes": scenes,
        ]
        let data = try JSONSerialization.data(
            withJSONObject: script,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try data.write(to: scriptURL, options: .atomic)

        if fm.fileExists(atPath: dirtyURL.path) {
            try fm.removeItem(at: dirtyURL)
        }
    }

    func restoreBackup() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: backupURL.path) else {
            throw DocEditError.refused("There is nothing to restore.")
        }
        let names = [storyboardURL.lastPathComponent, "timeline.json", "script.json", "documentary.mp4"]
        for name in names {
            let current = folder.appendingPathComponent(name)
            if fm.fileExists(atPath: current.path) {
                try? fm.removeItem(at: current)
            }
        }
        for name in names {
            let source = backupURL.appendingPathComponent(name)
            if fm.fileExists(atPath: source.path) {
                try fm.copyItem(at: source, to: folder.appendingPathComponent(name))
            }
        }
        try fm.removeItem(at: backupURL)
    }

    // MARK: - Private

    private func loadStoryboard() throws -> [String: Any] {
        let url = storyboardURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DocEditError.noScript
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw DocEditError.badScript("it could not be read")
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw DocEditError.badScript("it is not valid JSON")
        }
        guard let root = object as? [String: Any] else {
            throw DocEditError.badScript("it is not a JSON object")
        }
        guard (root["title"] as? [String: Any]) != nil else {
            throw DocEditError.badScript("it has no title")
        }
        guard (root["steps"] as? [[String: Any]]) != nil else {
            throw DocEditError.badScript("it has no steps")
        }
        guard (root["end"] as? [String: Any]) != nil else {
            throw DocEditError.badScript("it has no end")
        }
        return root
    }

    private func timelineTimes() -> [String: (start: Double?, end: Double?)] {
        guard let data = try? Data(contentsOf: timelineURL),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any],
              let scenes = root["scenes"] as? [[String: Any]] else {
            return [:]
        }
        var times: [String: (start: Double?, end: Double?)] = [:]
        for scene in scenes {
            guard let id = scene["id"] as? String else { continue }
            times[id] = (start: Self.doubleValue(scene["start"]),
                         end: Self.doubleValue(scene["end"]))
        }
        return times
    }

    /// Copies the original film into `.edit-backup` once. An existing backup
    /// is never overwritten.
    private func snapshotIfNeeded() throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: backupURL.path) else { return }
        try fm.createDirectory(at: backupURL, withIntermediateDirectories: true)
        for source in [storyboardURL, timelineURL, scriptURL, movieURL] {
            let destination = backupURL.appendingPathComponent(source.lastPathComponent)
            guard fm.fileExists(atPath: source.path),
                  !fm.fileExists(atPath: destination.path) else { continue }
            try fm.copyItem(at: source, to: destination)
        }
    }

    private func markDirty() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: backupURL.path) {
            try fm.createDirectory(at: backupURL, withIntermediateDirectories: true)
        }
        if !fm.fileExists(atPath: dirtyURL.path) {
            try Data().write(to: dirtyURL, options: .atomic)
        }
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let double = value as? Double { return double }
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }
}

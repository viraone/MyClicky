import Foundation

/// One number sequence for everything saved into Desktop/VIRADETH_RESUME:
/// screenshots (qwN.png) and photos sent from the phone (qwN.jpg).
enum CaptureNumbering {
    static func nextNumber(existingNames: [String]) -> Int {
        let used = existingNames.compactMap { name -> Int? in
            let lower = name.lowercased()
            guard lower.hasPrefix("qw") else { return nil }
            guard let dot = lower.lastIndex(of: ".") else { return nil }
            let ext = lower[lower.index(after: dot)...]
            guard ext == "png" || ext == "jpg" || ext == "jpeg" else { return nil }
            let digits = lower[lower.index(lower.startIndex, offsetBy: 2)..<dot]
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(digits)
        }
        return (used.max() ?? 0) + 1
    }

    /// The next free qwN.<ext> file in Desktop/VIRADETH_RESUME, creating the
    /// folder if needed.
    static func nextFileURL(ext: String) throws -> URL {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop/VIRADETH_RESUME", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return folder.appendingPathComponent("qw\(nextNumber(existingNames: existing)).\(ext)")
    }
}

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The text on the flyer. Defaults are the Friday 2027-01-22 show's copy.
struct FlyerShow: Codable, Equatable {
    var topLine: String = "LIVE STAND-UP IN SEATTLE"
    var titleLine1: String = "LOCAL COMEDY"
    var titleLine2: String = "SHOWCASE"
    var date: Date = FlyerDateText.defaultDate
    var showTime: String = "7:00–8:30 PM"
    var doorsTime: String = "6:30 PM"
    var venue: String = "RICKSHAW LOUNGE"
    var city: String = "SEATTLE"
}

/// One comic on the flyer. `photo` and `cutout` are file names inside the
/// storage folder's photos/ and cutouts/ folders.
struct FlyerComic: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var photo: String
    var cutout: String? = nil
    var info: FlyerCutoutInfo? = nil
    var zoom: Double = 1.0
    var lift: Double = 0
    var usedOriginalPhoto: Bool = false
}

struct FlyerMakerDocument: Codable, Equatable {
    var show: FlyerShow = FlyerShow()
    var comics: [FlyerComic] = []
}

/// What the flyer looked like when it was last saved as a PNG, and where the PNG went.
struct FlyerSavedMark: Codable, Equatable {
    var document: FlyerMakerDocument
    var path: String
}

enum FlyerDateText {
    static let defaultDate: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = DateComponents(year: 2027, month: 1, day: 22, hour: 12)
        return calendar.date(from: components) ?? Date()
    }()

    static func weekday(_ date: Date) -> String {
        let names = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
        let n = Calendar.current.component(.weekday, from: date)
        return names[n - 1]
    }

    static func monthDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date).uppercased()
    }

    static func year(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy"
        return formatter.string(from: date)
    }
}

enum FlyerMakerStore {
    static var defaultFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("MyClicky").appendingPathComponent("flyer-maker")
    }

    static func documentURL(in folder: URL) -> URL {
        return folder.appendingPathComponent("flyer.json")
    }

    static func photosFolder(_ folder: URL) -> URL {
        return folder.appendingPathComponent("photos")
    }

    static func cutoutsFolder(_ folder: URL) -> URL {
        return folder.appendingPathComponent("cutouts")
    }

    static func photoURL(named name: String, in folder: URL) -> URL {
        return photosFolder(folder).appendingPathComponent(name)
    }

    static func cutoutURL(named name: String, in folder: URL) -> URL {
        return cutoutsFolder(folder).appendingPathComponent(name)
    }

    static func load(from folder: URL) -> FlyerMakerDocument? {
        let url = documentURL(in: folder)
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(FlyerMakerDocument.self, from: data)
    }

    @discardableResult
    static func save(_ document: FlyerMakerDocument, to folder: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(document)
            try data.write(to: documentURL(in: folder), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func importPhoto(from source: URL, id: UUID, into folder: URL) -> String? {
        var ext = source.pathExtension.lowercased()
        if ext.isEmpty {
            ext = "jpg"
        }
        let name = "\(id.uuidString).\(ext)"
        let dest = photoURL(named: name, in: folder)
        do {
            try FileManager.default.createDirectory(at: photosFolder(folder), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: source, to: dest)
            return name
        } catch {
            return nil
        }
    }

    static func writeCutout(_ image: CGImage, id: UUID, into folder: URL) -> String? {
        let name = "\(id.uuidString).png"
        let url = cutoutURL(named: name, in: folder)
        do {
            try FileManager.default.createDirectory(at: cutoutsFolder(folder), withIntermediateDirectories: true)
        } catch {
            return nil
        }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return name
    }

    static func loadImage(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [String: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: 100_000
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func removeFiles(for comic: FlyerComic, in folder: URL) {
        try? FileManager.default.removeItem(at: photoURL(named: comic.photo, in: folder))
        if let cutout = comic.cutout {
            try? FileManager.default.removeItem(at: cutoutURL(named: cutout, in: folder))
        }
    }

    static func savedMarkURL(in folder: URL) -> URL {
        return folder.appendingPathComponent("saved.json")
    }

    static func loadSavedMark(from folder: URL) -> FlyerSavedMark? {
        let url = savedMarkURL(in: folder)
        guard let data = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(FlyerSavedMark.self, from: data)
    }

    @discardableResult
    static func writeSavedMark(_ mark: FlyerSavedMark, to folder: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(mark)
            try data.write(to: savedMarkURL(in: folder), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func fingerprint(_ document: FlyerMakerDocument) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(document)
    }
}

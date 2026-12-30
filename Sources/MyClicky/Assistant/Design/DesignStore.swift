import AppKit
import CoreText
import ImageIO

struct DesignProjectInfo: Identifiable, Equatable {
    var id: UUID
    var name: String
    var modified: Date
}

struct DesignBrandKit: Codable, Equatable {
    var colors: [DesignColor] = []
    var fontName: String = "Helvetica Neue"
    var logoFile: String? = nil
}

enum DesignStore {
    private static let cache = NSCache<NSString, CGImage>()
    private static var names: [String: (date: Date, name: String)] = [:]

    static var defaultRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("MyClicky/design", isDirectory: true)
    }

    static func projectFolder(_ id: UUID, root: URL) -> URL {
        root.appendingPathComponent("projects", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func assetsFolder(_ id: UUID, root: URL) -> URL {
        projectFolder(id, root: root).appendingPathComponent("assets", isDirectory: true)
    }

    static func save(_ doc: DesignDocument, root: URL) -> Bool {
        let folder = projectFolder(doc.id, root: root)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: assetsFolder(doc.id, root: root), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(doc) else { return false }
        let url = folder.appendingPathComponent("design.json")
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }

    static func load(_ id: UUID, root: URL) -> DesignDocument? {
        let url = projectFolder(id, root: root).appendingPathComponent("design.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DesignDocument.self, from: data)
    }

    static func list(root: URL) -> [DesignProjectInfo] {
        let dir = root.appendingPathComponent("projects", isDirectory: true)
        return entries(in: dir)
    }

    private static func entries(in dir: URL) -> [DesignProjectInfo] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        var results: [DesignProjectInfo] = []
        for url in urls {
            guard let id = UUID(uuidString: url.lastPathComponent) else { continue }
            let json = url.appendingPathComponent("design.json")
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: json.path),
                  let mod = attrs[.modificationDate] as? Date else { continue }
            let path = json.path
            if let cached = names[path], cached.date == mod {
                results.append(DesignProjectInfo(id: id, name: cached.name, modified: mod))
                continue
            }
            guard let data = try? Data(contentsOf: json),
                  let doc = try? JSONDecoder().decode(DesignDocument.self, from: data) else { continue }
            names[path] = (date: mod, name: doc.name)
            results.append(DesignProjectInfo(id: id, name: doc.name, modified: mod))
        }
        return results.sorted { $0.modified > $1.modified }
    }

    static func delete(_ id: UUID, root: URL) -> Bool {
        let folder = projectFolder(id, root: root)
        do { try FileManager.default.trashItem(at: folder, resultingItemURL: nil); return true } catch { return false }
    }

    static func importAsset(_ url: URL, project: UUID, root: URL) -> String? {
        let dest = assetsFolder(project, root: root)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        let ext = url.pathExtension.lowercased()
        let name = UUID().uuidString + "." + ext
        let target = dest.appendingPathComponent(name)
        do { try FileManager.default.copyItem(at: url, to: target); return name } catch { return nil }
    }

    static func imageSize(file: String, project: UUID, root: URL) -> CGSize {
        guard let img = loadImage(file: file, project: project, root: root) else { return .zero }
        return CGSize(width: img.width, height: img.height)
    }

    static func loadImage(file: String, project: UUID, root: URL) -> CGImage? {
        let url = assetsFolder(project, root: root).appendingPathComponent(file)
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let img = FlyerMakerStore.loadImage(at: url) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    static func saveTemplate(_ doc: DesignDocument, name: String, root: URL) -> Bool {
        let newId = UUID()
        let dest = root.appendingPathComponent("templates", isDirectory: true)
            .appendingPathComponent(newId.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        var copy = doc
        copy.id = newId
        copy.name = name
        guard let data = try? JSONEncoder().encode(copy) else { return false }
        do { try data.write(to: dest.appendingPathComponent("design.json"), options: .atomic) } catch { return false }
        let srcAssets = assetsFolder(doc.id, root: root)
        let dstAssets = dest.appendingPathComponent("assets", isDirectory: true)
        try? FileManager.default.copyItem(at: srcAssets, to: dstAssets)
        return true
    }

    static func templates(root: URL) -> [DesignProjectInfo] {
        let dir = root.appendingPathComponent("templates", isDirectory: true)
        return entries(in: dir)
    }

    static func documentFromTemplate(_ id: UUID, root: URL) -> DesignDocument? {
        let tDir = root.appendingPathComponent("templates", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        let json = tDir.appendingPathComponent("design.json")
        guard let data = try? Data(contentsOf: json),
              var doc = try? JSONDecoder().decode(DesignDocument.self, from: data) else { return nil }
        let newId = UUID()
        doc.id = newId
        let destAssets = assetsFolder(newId, root: root)
        try? FileManager.default.createDirectory(at: destAssets, withIntermediateDirectories: true)
        let srcAssets = tDir.appendingPathComponent("assets", isDirectory: true)
        try? FileManager.default.copyItem(at: srcAssets, to: destAssets)
        _ = save(doc, root: root)
        return doc
    }

    static func loadBrand(root: URL) -> DesignBrandKit {
        let url = root.appendingPathComponent("brand.json")
        guard let data = try? Data(contentsOf: url) else { return DesignBrandKit() }
        return (try? JSONDecoder().decode(DesignBrandKit.self, from: data)) ?? DesignBrandKit()
    }

    static func saveBrand(_ kit: DesignBrandKit, root: URL) -> Bool {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(kit) else { return false }
        let url = root.appendingPathComponent("brand.json")
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }

    static func importFont(_ url: URL, root: URL) -> String? {
        let fontsDir = root.appendingPathComponent("fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: fontsDir, withIntermediateDirectories: true)
        let dest = fontsDir.appendingPathComponent(url.lastPathComponent)
        // Importing the same font again just registers the copy that is already there.
        if !FileManager.default.fileExists(atPath: dest.path) {
            do { try FileManager.default.copyItem(at: url, to: dest) } catch { return nil }
        }
        CTFontManagerRegisterFontsForURL(dest as CFURL, .process, nil)
        guard let descs = CTFontManagerCreateFontDescriptorsFromURL(dest as CFURL) as? [CTFontDescriptor],
              let first = descs.first,
              let family = CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String else { return nil }
        return family
    }

    static func registerFonts(root: URL) {
        let dir = root.appendingPathComponent("fonts", isDirectory: true)
        guard let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

import AppKit
import ImageIO

struct DesignChatAttachment: Identifiable, Equatable, Sendable {
    let id = UUID()
    let url: URL       // our own copy
    let name: String   // what the person sees
    let width: Int
    let height: Int
}

enum DesignChatAttachments {
    static let limit = 4

    nonisolated(unsafe) private static let thumbnails = NSCache<NSURL, NSImage>()

    /// A small picture for the composer, decoded once.
    static func thumbnail(_ attachment: DesignChatAttachment) -> NSImage {
        if let cached = thumbnails.object(forKey: attachment.url as NSURL) { return cached }
        let image = jpeg(attachment, maxSide: 168).flatMap(NSImage.init(data:)) ?? NSImage()
        thumbnails.setObject(image, forKey: attachment.url as NSURL)
        return image
    }

    static func make(from source: URL, folder: URL) -> DesignChatAttachment? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ext = source.pathExtension.lowercased()
        let dest = folder.appendingPathComponent(UUID().uuidString + "." + ext)
        do { try FileManager.default.copyItem(at: source, to: dest) } catch { return nil }
        return checked(dest, name: source.lastPathComponent)
    }

    static func make(data: Data, ext: String, name: String, folder: URL) -> DesignChatAttachment? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appendingPathComponent(UUID().uuidString + "." + ext.lowercased())
        do { try data.write(to: dest) } catch { return nil }
        return checked(dest, name: name)
    }

    /// A small upright JPEG of the picture, for the AI to look at.
    static func jpeg(_ attachment: DesignChatAttachment, maxSide: Int = 1024) -> Data? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ] as [CFString: Any] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(attachment.url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    static func fromPasteboard(_ pasteboard: NSPasteboard, folder: URL) -> [DesignChatAttachment] {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return urls.compactMap { make(from: $0, folder: folder) }
        }
        for (type, ext) in [(NSPasteboard.PasteboardType.png, "png"), (.tiff, "tiff")] {
            if let data = pasteboard.data(forType: type) {
                return [make(data: data, ext: ext, name: "Pasted picture.\(ext)", folder: folder)].compactMap { $0 }
            }
        }
        return []
    }

    /// Keeps the copy only if it really is a picture.
    private static func checked(_ url: URL, name: String) -> DesignChatAttachment? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return DesignChatAttachment(url: url, name: name, width: width, height: height)
    }
}

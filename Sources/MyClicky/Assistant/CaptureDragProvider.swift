import AppKit
import UniformTypeIdentifiers

enum CaptureDragProvider {
    static func itemProvider(image: NSImage?, url: URL?, preferImagePixels: Bool, attachmentKind: AssistantState.AttachmentKind) -> NSItemProvider {
        if attachmentKind == .file {
            if let url {
                return NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }
        }
        if let image {
            var fileURL: URL?
            if !preferImagePixels, let url, FileManager.default.fileExists(atPath: url.path) {
                fileURL = url
            } else {
                fileURL = stagingPNGURL(for: image, fileName: url?.lastPathComponent ?? "peeky-capture.png")
            }
            let provider = (fileURL != nil ? NSItemProvider(contentsOf: fileURL!) : nil) ?? NSItemProvider()
            provider.registerObject(image, visibility: .all)
            return provider
        }
        return NSItemProvider()
    }

    static func stagingPNGURL(for image: NSImage, fileName: String) -> URL? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            return nil
        }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("PeekyDrag", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            var finalName = fileName
            if !finalName.lowercased().hasSuffix(".png") {
                finalName = (finalName as NSString).deletingPathExtension + ".png"
            }
            let fileURL = tempDir.appendingPathComponent(finalName)
            try pngData.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }
}

import AppKit
import OSLog

private let log = Logger(subsystem: "com.myclicky", category: "photosave")

/// Saves a photo sent from the phone straight into Desktop/VIRADETH_RESUME —
/// a one-tap replacement for "save to Photos, send to a WhatsApp group,
/// switch to the Mac, open WhatsApp, download the attachment". The photo is
/// also put on the Mac clipboard so it can be pasted straight into an app.
enum PhotoSaveActions {
    private static let folderName = "VIRADETH_RESUME"

    /// The most recent photo saved by `save(_:status:)`, used by the Peeky
    /// Capture tab to show the latest phone photo on the Mac.
    static var lastSavedURL: URL?

    @MainActor
    static func save(_ imageData: Data, status: @escaping (_ message: String, _ ok: Bool) -> Void) {
        ActivityLog.recordAction("save-photo-to-desktop", ["bytes": "\(imageData.count)"])
        log.notice("save \(imageData.count) bytes")
        guard let image = NSImage(data: imageData) else {
            status("That photo couldn't be decoded.", false)
            return
        }
        guard let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else {
            status("Couldn't find your Desktop folder.", false)
            return
        }
        let folder = desktop.appendingPathComponent(folderName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            log.error("couldn't create \(folderName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            status("Couldn't create the \(folderName) folder: \(error.localizedDescription)", false)
            return
        }
        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let name = "qw\(CaptureNumbering.nextNumber(existingNames: existing)).jpg"
        let url = folder.appendingPathComponent(name)
        do {
            try imageData.write(to: url)
            lastSavedURL = url
            log.notice("saved to \(url.path, privacy: .public)")
            let copied = copyToClipboard(image, jpeg: imageData)
            status("Saved to \(folderName) — \(name)" + (copied ? " · copied to clipboard" : ""), true)
        } catch {
            log.error("write failed: \(error.localizedDescription, privacy: .public)")
            status("Couldn't save to \(folderName): \(error.localizedDescription)", false)
        }
    }

    /// Shows the most recent saved phone photo in the Peeky Capture tab.
    /// Calls `show` with the image and its URL when a valid photo exists,
    /// otherwise reports a failure via `status`.
    static func showLast(show: (NSImage, URL) -> Void, status: (String) -> Void) {
        guard let url = lastSavedURL,
              FileManager.default.fileExists(atPath: url.path),
              let image = NSImage(contentsOf: url),
              image.isValid else {
            status("PEEKY_CAPTURE_STATUS FAIL\tNo phone photo yet - pick one with Photos first")
            return
        }
        show(image, url)
        status("PEEKY_CAPTURE_STATUS OK\t\(url.lastPathComponent) is in Peeky Capture")
    }

    /// Puts the photo on the general pasteboard as both JPEG and TIFF, so it
    /// pastes into Messages, Mail, Docs, Preview and chat apps alike.
    @MainActor
    private static func copyToClipboard(_ image: NSImage, jpeg: Data) -> Bool {
        let item = NSPasteboardItem()
        item.setData(jpeg, forType: NSPasteboard.PasteboardType("public.jpeg"))
        if let tiff = image.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.writeObjects([item])
        if !ok { log.error("couldn't write the photo to the clipboard") }
        return ok
    }
}

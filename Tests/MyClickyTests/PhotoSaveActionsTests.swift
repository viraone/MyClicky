import XCTest
import AppKit
@testable import MyClicky

@MainActor
final class PhotoSaveActionsTests: XCTestCase {
    func testShowLastReportsFailureWhenNoPhotoSaved() {
        let original = PhotoSaveActions.lastSavedURL
        defer { PhotoSaveActions.lastSavedURL = original }
        PhotoSaveActions.lastSavedURL = nil

        var showCount = 0
        var statusMessages: [String] = []
        PhotoSaveActions.showLast(show: { _, _ in showCount += 1 }, status: { statusMessages.append($0) })

        XCTAssertEqual(showCount, 0)
        XCTAssertEqual(statusMessages.count, 1)
        XCTAssertTrue(statusMessages[0].hasPrefix("PEEKY_CAPTURE_STATUS FAIL"))
    }

    func testShowLastShowsTheMostRecentPhoto() throws {
        let original = PhotoSaveActions.lastSavedURL
        defer { PhotoSaveActions.lastSavedURL = original }

        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus()
        NSColor.red.setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            XCTFail("Could not build a PNG")
            return
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("peeky-test-\(UUID().uuidString).png")
        try png.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        PhotoSaveActions.lastSavedURL = url

        var shown: [(NSImage, URL)] = []
        var statusMessages: [String] = []
        PhotoSaveActions.showLast(show: { shown.append(($0, $1)) }, status: { statusMessages.append($0) })

        XCTAssertEqual(shown.count, 1)
        XCTAssertEqual(shown[0].1, url)
        XCTAssertGreaterThan(shown[0].0.size.width, 0)
        XCTAssertEqual(statusMessages.count, 1)
        XCTAssertTrue(statusMessages[0].hasPrefix("PEEKY_CAPTURE_STATUS OK"))
        XCTAssertTrue(statusMessages[0].contains(url.lastPathComponent))
    }
}


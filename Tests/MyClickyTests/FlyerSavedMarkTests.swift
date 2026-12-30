import XCTest
@testable import MyClicky

@MainActor
final class FlyerSavedMarkTests: XCTestCase {
    func testSavedMarkTracksFlyerChanges() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("FlyerSavedMarkTests-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let model = FlyerMakerModel(folder: folder)
        XCTAssertNil(model.savedMark)
        XCTAssertTrue(model.hasUnsavedChanges)

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pngURL = folder.appendingPathComponent("flyer.png")
        try Data("dummy".utf8).write(to: pngURL)
        model.markSaved(model.document, to: pngURL)
        XCTAssertFalse(model.hasUnsavedChanges)

        model.show.venue = "ELSEWHERE"
        XCTAssertTrue(model.hasUnsavedChanges)
        model.show.venue = "RICKSHAW LOUNGE"
        XCTAssertFalse(model.hasUnsavedChanges)

        let reopened = FlyerMakerModel(folder: folder)
        XCTAssertFalse(reopened.hasUnsavedChanges)
        XCTAssertEqual(reopened.savedFileURL?.lastPathComponent, "flyer.png")

        try FileManager.default.removeItem(at: pngURL)
        XCTAssertTrue(reopened.hasUnsavedChanges)
    }
}

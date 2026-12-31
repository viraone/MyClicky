import XCTest
@testable import MyClicky

@MainActor
final class ShowAndTellRecorderTests: XCTestCase {

    func testNormalizedInsideFrame() {
        let point = ShowAndTellRecorder.normalized(
            CGPoint(x: 150, y: 250),
            in: CGRect(x: 100, y: 200, width: 200, height: 100)
        )
        XCTAssertEqual(point.x, 0.25, accuracy: 0.001)
        XCTAssertEqual(point.y, 0.5, accuracy: 0.001)
    }

    func testNormalizedClampsToZero() {
        let point = ShowAndTellRecorder.normalized(
            CGPoint(x: 0, y: 900),
            in: CGRect(x: 100, y: 200, width: 200, height: 100)
        )
        XCTAssertEqual(point.x, 0, accuracy: 0.001)
        XCTAssertEqual(point.y, 0, accuracy: 0.001)
    }

    func testFolderName() {
        let name = ShowAndTellRecorder.folderName(for: Date())
        XCTAssertTrue(name.hasPrefix("Guide "))
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains(":"))
    }
}

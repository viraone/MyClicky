import XCTest
@testable import MyClicky

final class CaptureNumberingTests: XCTestCase {
    func testEmptyFolderStartsAtOne() {
        XCTAssertEqual(CaptureNumbering.nextNumber(existingNames: []), 1)
    }

    func testPhotosAndScreenshotsShareOneSequence() {
        XCTAssertEqual(CaptureNumbering.nextNumber(existingNames: ["qw33.png", "qw34.png"]), 35)
        XCTAssertEqual(CaptureNumbering.nextNumber(existingNames: ["qw34.png", "qw35.jpg"]), 36)
        XCTAssertEqual(CaptureNumbering.nextNumber(existingNames: ["qw2.png", "qw7.JPG", "qw3.jpeg"]), 8)
    }

    func testIgnoresNamesThatAreNotCounterFiles() {
        let names = [
            "Photo from phone 2026-11-09 at 9.07.46 PM.jpg",
            "qw.png", "qwerty.png", "qw12 copy.png", "qw-3.png", "qw9.txt", "qw99", ".DS_Store", "qw4.png",
        ]
        XCTAssertEqual(CaptureNumbering.nextNumber(existingNames: names), 5)
    }
}

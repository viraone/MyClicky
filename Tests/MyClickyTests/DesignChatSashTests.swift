import XCTest
@testable import MyClicky

final class DesignChatSashTests: XCTestCase {
    func testClampNormal() {
        XCTAssertEqual(DesignChatWidth.clamp(300, total: 1400), 300)
    }

    func testClampBelowMinimum() {
        XCTAssertEqual(DesignChatWidth.clamp(100, total: 1400), 260)
    }

    func testClampAboveMaximum() {
        XCTAssertEqual(DesignChatWidth.clamp(2000, total: 1400), 1040)
    }

    func testClampNarrowTotal() {
        XCTAssertEqual(DesignChatWidth.clamp(500, total: 500), 260)
    }

    func testToggled() {
        XCTAssertEqual(DesignChatWidth.toggled(300, total: 1600), 640)
        XCTAssertEqual(DesignChatWidth.toggled(640, total: 1600), 300)
        XCTAssertEqual(DesignChatWidth.toggled(400, total: 1600), 300)
        XCTAssertEqual(DesignChatWidth.toggled(300, total: 800), 440)
    }

    func testCloses() {
        XCTAssertTrue(DesignChatWidth.closes(129))
        XCTAssertFalse(DesignChatWidth.closes(130))
        XCTAssertFalse(DesignChatWidth.closes(260))
    }
}

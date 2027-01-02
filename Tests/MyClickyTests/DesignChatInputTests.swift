import XCTest
@testable import MyClicky

final class DesignChatInputTests: XCTestCase {
    func testLines() {
        XCTAssertEqual(DesignChatInput.lines(start: 1, up: 0), 1)
        XCTAssertEqual(DesignChatInput.lines(start: 1, up: 34), 3)
        XCTAssertEqual(DesignChatInput.lines(start: 5, up: -34), 3)
        XCTAssertEqual(DesignChatInput.lines(start: 2, up: -500), 1)
        XCTAssertEqual(DesignChatInput.lines(start: 2, up: 5000), 20)
    }
}

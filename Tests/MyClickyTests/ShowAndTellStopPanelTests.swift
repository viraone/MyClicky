import XCTest
import AppKit
@testable import MyClicky

@MainActor
final class ShowAndTellStopPanelTests: XCTestCase {
    func testShowAndHidePanel() {
        let stop = ShowAndTellStopPanel()
        stop.show(recorder: ShowAndTellRecorder.shared)
        XCTAssertNotNil(stop.panel)
        XCTAssertEqual(stop.panel?.level, .statusBar)
        XCTAssertTrue(stop.panel!.isVisible)
        stop.hide()
        XCTAssertNil(stop.panel)
    }
}

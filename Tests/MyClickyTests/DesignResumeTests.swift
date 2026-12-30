import XCTest
@testable import MyClicky

@MainActor
final class DesignResumeTests: XCTestCase {

    /// A screenshot taken while designing closes Design and sets designPaused true.
    func testScreenshotWhileDesigningPausesDesign() {
        let state = AssistantState()
        state.tab = .captureDictate
        state.designing = true
        XCTAssertFalse(state.designPaused)

        state.captureImage = NSImage(size: NSSize(width: 4, height: 4))

        XCTAssertFalse(state.designing)
        XCTAssertTrue(state.designPaused)
    }

    /// Going back (designing = true) clears designPaused.
    func testGoingBackClearsDesignPaused() {
        let state = AssistantState()
        state.tab = .captureDictate
        state.designing = true
        state.captureImage = NSImage(size: NSSize(width: 4, height: 4))
        XCTAssertTrue(state.designPaused)

        state.designing = true

        XCTAssertFalse(state.designPaused)
    }

    /// Leaving on purpose (designing = true, then state.open(.captureDictate))
    /// leaves designPaused false and designing false.
    func testLeavingOnPurposeKeepsDesignPausedFalse() {
        let state = AssistantState()
        state.tab = .captureDictate
        state.designing = true

        state.open(.captureDictate)

        XCTAssertFalse(state.designing)
        XCTAssertFalse(state.designPaused)
    }

    /// Coming from another tab (designing = true, state.tab = .flyerMaker,
    /// state.open(.captureDictate)) gives designPaused true.
    func testComingFromAnotherTabSetsDesignPaused() {
        let state = AssistantState()
        state.tab = .captureDictate
        state.designing = true
        state.tab = .flyerMaker

        state.open(.captureDictate)

        XCTAssertTrue(state.designPaused)
    }

    /// A screenshot taken when not designing leaves designPaused false.
    func testScreenshotWhenNotDesigningLeavesDesignPausedFalse() {
        let state = AssistantState()
        state.tab = .captureDictate
        XCTAssertFalse(state.designing)

        state.captureImage = NSImage(size: NSSize(width: 4, height: 4))

        XCTAssertFalse(state.designPaused)
    }
}

import XCTest
@testable import MyClicky

final class ScreenCaptureWindowTests: XCTestCase {
    func testAppKitFrameConvertsFromQuartzTopLeft() {
        let quartzFrame = CGRect(x: 100, y: 200, width: 400, height: 300)
        let primaryScreenHeight: CGFloat = 1000
        let appKitFrame = ScreenCaptureService.appKitFrame(fromQuartz: quartzFrame, primaryScreenHeight: primaryScreenHeight)
        let expected = CGRect(x: 100, y: 500, width: 400, height: 300)
        XCTAssertEqual(appKitFrame, expected)
    }

    func testTopmostWindowPicksFirstMatchingFrontToBack() {
        let front = CaptureWindowCandidate(
            id: 1,
            title: "Front",
            ownerName: "App",
            frame: CGRect(x: 0, y: 0, width: 100, height: 100)
        )
        let back = CaptureWindowCandidate(
            id: 2,
            title: "Back",
            ownerName: "App",
            frame: CGRect(x: 50, y: 50, width: 100, height: 100)
        )
        let candidates = [front, back]
        
        let pointInsideBoth = CGPoint(x: 60, y: 60)
        let result = ScreenCaptureService.topmostWindow(at: pointInsideBoth, in: candidates)
        XCTAssertEqual(result?.id, 1)
        
        let pointOutside = CGPoint(x: 200, y: 200)
        let nilResult = ScreenCaptureService.topmostWindow(at: pointOutside, in: candidates)
        XCTAssertNil(nilResult)
    }
}

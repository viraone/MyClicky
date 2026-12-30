import XCTest
@testable import MyClicky

@MainActor
final class FlyerComicListTests: XCTestCase {
    func testOnlyTheDefaultNameCountsAsAPlaceholder() {
        XCTAssertTrue(FlyerComicList.isPlaceholder("COMIC #3"))
        XCTAssertFalse(FlyerComicList.isPlaceholder("Alex Example"))
        XCTAssertFalse(FlyerComicList.isPlaceholder("COMIC #3 Alex"))
    }

    func testThumbnailCropIsCentredOnTheFaceAndStaysInside() {
        let centred = FlyerCutoutInfo(w: 1000, h: 1000, fx: 500, fy: 500, fw: 200)
        XCTAssertEqual(FlyerComicList.faceCrop(centred), CGRect(x: 330, y: 330, width: 340, height: 340))
        let corner = FlyerCutoutInfo(w: 1000, h: 600, fx: 990, fy: 10, fw: 800)
        XCTAssertEqual(FlyerComicList.faceCrop(corner), CGRect(x: 400, y: 0, width: 600, height: 600))
    }
}

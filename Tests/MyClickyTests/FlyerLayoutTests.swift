import XCTest
@testable import MyClicky

final class FlyerLayoutTests: XCTestCase {

    func testTwoComicsMakeOneRow() {
        let layout = FlyerLayout(count: 2)
        XCTAssertEqual(layout.cols, 2)
        XCTAssertEqual(layout.rows, 1)
        XCTAssertEqual(layout.cardWidth, 473, accuracy: 0.001)
        XCTAssertEqual(layout.cardHeight, 588, accuracy: 0.001)
        XCTAssertEqual(layout.gridTop, 458, accuracy: 0.001)
        XCTAssertEqual(layout.gridHeight, 588, accuracy: 0.001)
        XCTAssertEqual(layout.footerTop, 1082, accuracy: 0.001)
        XCTAssertEqual(layout.plateHeight, 78, accuracy: 0.001)
        XCTAssertEqual(layout.nameSize, 54, accuracy: 0.001)
        XCTAssertTrue(layout.isSingleRow)
        XCTAssertEqual(layout.cardFrames.count, 2)
        XCTAssertEqual(layout.cardFrames[0].minX, 54, accuracy: 0.001)
        XCTAssertEqual(layout.cardFrames[0].minY, 458, accuracy: 0.001)
        XCTAssertEqual(layout.cardFrames[1].minX, 553, accuracy: 0.001)
    }

    func testFourComicsMakeTwoColumnsAndTwoRows() {
        let layout = FlyerLayout(count: 4)
        XCTAssertEqual(layout.cols, 2)
        XCTAssertEqual(layout.rows, 2)
        XCTAssertEqual(layout.cardWidth, 473, accuracy: 0.001)
        XCTAssertEqual(layout.cardHeight, 356, accuracy: 0.001)
        XCTAssertEqual(layout.gridTop, 362, accuracy: 0.001)
        XCTAssertEqual(layout.footerTop, 1126, accuracy: 0.001)
        XCTAssertEqual(layout.plateHeight, 56, accuracy: 0.001)
        XCTAssertEqual(layout.nameSize, 36, accuracy: 0.001)
        XCTAssertFalse(layout.isSingleRow)
        XCTAssertEqual(layout.cardFrames[1], CGRect(x: 553, y: 362, width: 473, height: 356))
        XCTAssertEqual(layout.cardFrames[2], CGRect(x: 54, y: 744, width: 473, height: 356))
        XCTAssertEqual(layout.cardFrames[3], CGRect(x: 553, y: 744, width: 473, height: 356))
    }

    func testSixComicsMakeThreeColumnsAndTwoRows() {
        let layout = FlyerLayout(count: 6)
        XCTAssertEqual(layout.cols, 3)
        XCTAssertEqual(layout.rows, 2)
        XCTAssertEqual(layout.cardWidth, 920.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(layout.cardHeight, 356, accuracy: 0.001)
        XCTAssertEqual(layout.cardFrames[1].minX, 54 + 920.0 / 3.0 + 26, accuracy: 0.001)
        XCTAssertEqual(layout.cardFrames[3].minY, 744, accuracy: 0.001)
        XCTAssertEqual(layout.nameSize, 36, accuracy: 0.001)
    }

    func testCountsFromZeroToEightAreSafe() {
        for n in 0...8 {
            let layout = FlyerLayout(count: n)
            XCTAssertEqual(layout.cardFrames.count, n)
            if n == 0 {
                XCTAssertEqual(layout.cols, 0)
                XCTAssertEqual(layout.rows, 1)
                XCTAssertEqual(layout.footerTop, 1082, accuracy: 0.001)
                XCTAssertTrue(layout.cardFrames.isEmpty)
            } else {
                XCTAssertGreaterThan(layout.cardWidth, 0)
                XCTAssertGreaterThan(layout.cardHeight, 0)
                for f in layout.cardFrames {
                    XCTAssertGreaterThanOrEqual(f.minX, 54)
                    XCTAssertLessThanOrEqual(f.maxX, 1026 + 0.001)
                    XCTAssertLessThanOrEqual(f.maxY, 1296 + 0.001)
                    XCTAssertFalse(f.width.isNaN)
                }
            }
        }
        let layout5 = FlyerLayout(count: 5)
        XCTAssertEqual(layout5.cols, 3)
        XCTAssertEqual(layout5.rows, 2)
        let layout7 = FlyerLayout(count: 7)
        XCTAssertEqual(layout7.cols, 4)
        XCTAssertEqual(layout7.rows, 2)
        let layout8 = FlyerLayout(count: 8)
        XCTAssertEqual(layout8.cols, 4)
        XCTAssertEqual(layout8.rows, 2)
    }

    func testPhotoFrameCentresTheFaceAndLeavesTheBorder() {
        let layout = FlyerLayout(count: 1)
        let info = FlyerCutoutInfo(w: 1000, h: 1000, fx: 500, fy: 500, fw: 400)
        let frame = layout.photoFrame(index: 0, info: info, zoom: 1, lift: 0)
        XCTAssertEqual(frame.minX, 60, accuracy: 0.01)
        XCTAssertEqual(frame.minY, 172.04, accuracy: 0.01)
        XCTAssertEqual(frame.width, 972, accuracy: 0.01)
        XCTAssertEqual(frame.height, 972, accuracy: 0.01)
    }

    func testZoomAndLiftApplyOnEveryLayout() {
        let info = FlyerCutoutInfo(w: 1000, h: 1000, fx: 500, fy: 500, fw: 400)
        let layout1 = FlyerLayout(count: 1)
        let base1 = layout1.photoFrame(index: 0, info: info, zoom: 1, lift: 0)
        let lifted1 = layout1.photoFrame(index: 0, info: info, zoom: 1, lift: 18)
        XCTAssertEqual(lifted1.minY, base1.minY - 18, accuracy: 0.001)

        let layout4 = FlyerLayout(count: 4)
        let base4 = layout4.photoFrame(index: 0, info: info, zoom: 1, lift: 0)
        let lifted4 = layout4.photoFrame(index: 0, info: info, zoom: 1, lift: 18)
        XCTAssertEqual(base4.width, 364.9, accuracy: 0.05)
        XCTAssertEqual(lifted4.minY, base4.minY - 18, accuracy: 0.001)
        let zoomed4 = layout4.photoFrame(index: 0, info: info, zoom: 2, lift: 0)
        XCTAssertEqual(zoomed4.width, 729.8, accuracy: 0.05)
    }

    func testZoomMakesThePhotoBigger() {
        let layout = FlyerLayout(count: 1)
        let info = FlyerCutoutInfo(w: 1000, h: 1000, fx: 500, fy: 500, fw: 400)
        let frameZoom2 = layout.photoFrame(index: 0, info: info, zoom: 2, lift: 0)
        XCTAssertEqual(frameZoom2.width, 999.6, accuracy: 0.05)
        XCTAssertEqual(frameZoom2.minX, 46.2, accuracy: 0.05)
        let frameZoom1 = layout.photoFrame(index: 0, info: info, zoom: 1, lift: 0)
        XCTAssertEqual(frameZoom1.width, 972, accuracy: 0.01)
    }

    func testPlateSitsAcrossTheBottomOfTheCard() {
        let layout = FlyerLayout(count: 4)
        let plate = layout.plateFrame(at: 0)
        XCTAssertEqual(plate, CGRect(x: 54, y: 662, width: 473, height: 56))
    }

    func testFaceFallbackUsesTheVisionDefaultBox() {
        let info = FlyerCutoutInfo.faceFallback(w: 1000, h: 2000)
        XCTAssertEqual(info.w, 1000, accuracy: 0.001)
        XCTAssertEqual(info.h, 2000, accuracy: 0.001)
        XCTAssertEqual(info.fx, 500, accuracy: 0.001)
        XCTAssertEqual(info.fy, 600, accuracy: 0.001)
        XCTAssertEqual(info.fw, 400, accuracy: 0.001)
    }

    func testTitleAndFooterScaleOnlyOnMultipleRows() {
        let layout1 = FlyerLayout(count: 2)
        XCTAssertEqual(layout1.titleScaleX, 1, accuracy: 0.001)
        XCTAssertEqual(layout1.titleScaleY, 1, accuracy: 0.001)
        XCTAssertEqual(layout1.footerScale, 1, accuracy: 0.001)

        let layout2 = FlyerLayout(count: 4)
        XCTAssertEqual(layout2.titleScaleX, 0.92, accuracy: 0.001)
        XCTAssertEqual(layout2.titleScaleY, 0.72, accuracy: 0.001)
        XCTAssertEqual(layout2.footerScale, 0.83, accuracy: 0.001)
    }
}

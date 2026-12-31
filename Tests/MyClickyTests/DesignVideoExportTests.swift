import XCTest
@testable import MyClicky
import AVFoundation

final class DesignVideoExportTests: XCTestCase {

    private func makePage() -> DesignPage {
        var page = DesignPage()
        var a = DesignElement(kind: .rectangle)
        a.x = 20; a.y = 20; a.width = 100; a.height = 40
        var b = DesignElement(kind: .rectangle)
        b.x = 20; b.y = 100; b.width = 100; b.height = 40
        page.elements = [a, b]
        return page
    }

    func testSettled() {
        let page = makePage()
        let size = CGSize(width: 200, height: 200)
        XCTAssertEqual(DesignVideoExport.settled(page: page, size: size), 0.95, accuracy: 0.001)
    }

    func testFrameAtTimeZero() {
        let page = makePage()
        let size = CGSize(width: 200, height: 200)
        let f = DesignVideoExport.frame(page: page, size: size, time: 0)
        XCTAssertEqual(f.elements[0].opacity, 0, accuracy: 0.001)
        XCTAssertEqual(f.elements[0].y, 80, accuracy: 0.001)
        XCTAssertEqual(f.elements[1].y, 160, accuracy: 0.001)
    }

    func testFrameAtTimeTen() {
        let page = makePage()
        let size = CGSize(width: 200, height: 200)
        let f = DesignVideoExport.frame(page: page, size: size, time: 10)
        XCTAssertEqual(f.elements.count, page.elements.count)
        for i in 0..<page.elements.count {
            XCTAssertEqual(f.elements[i].opacity, page.elements[i].opacity, accuracy: 0.001)
            XCTAssertEqual(f.elements[i].y, page.elements[i].y, accuracy: 0.001)
            XCTAssertEqual(f.elements[i].x, page.elements[i].x, accuracy: 0.001)
            XCTAssertEqual(f.elements[i].width, page.elements[i].width, accuracy: 0.001)
            XCTAssertEqual(f.elements[i].height, page.elements[i].height, accuracy: 0.001)
        }
    }

    func testFrameAtTime035() {
        let page = makePage()
        let size = CGSize(width: 200, height: 200)
        let f = DesignVideoExport.frame(page: page, size: size, time: 0.35)
        XCTAssertEqual(f.elements[1].opacity, 0, accuracy: 0.001)
        XCTAssertGreaterThan(f.elements[0].opacity, 0.9)
    }

    func testExport() async throws {
        let page = makePage()
        let size = CGSize(width: 200, height: 200)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")

        let success = DesignVideoExport.export(page: page, size: size, to: url, duration: 1, fps: 10, loader: { _ in nil })
        XCTAssertTrue(success)

        let asset = AVURLAsset(url: url)
        let seconds = try await asset.load(.duration).seconds
        XCTAssertEqual(seconds, 1.0, accuracy: 0.11)

        let tracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertFalse(tracks.isEmpty)
        let track = tracks[0]
        let naturalSize = try await track.load(.naturalSize)
        XCTAssertEqual(naturalSize.width, 200, accuracy: 0.5)
        XCTAssertEqual(naturalSize.height, 200, accuracy: 0.5)

        try? FileManager.default.removeItem(at: url)
    }
}

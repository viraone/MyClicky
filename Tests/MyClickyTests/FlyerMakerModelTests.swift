import XCTest
import CoreGraphics
@testable import MyClicky

@MainActor
final class FlyerMakerModelTests: XCTestCase {

    private func makeTempFolder() -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func makeTinyPNG() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".png")
        let width = 8
        let height = 8
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return url
    }

    func testEmptyFolderStartsFromDefaults() {
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = FlyerMakerModel(folder: folder)
        XCTAssertTrue(model.comics.isEmpty)
        XCTAssertEqual(model.show, FlyerShow())
        XCTAssertNotNil(model.preview)
        XCTAssertEqual(model.preview?.width, 540)
        XCTAssertEqual(model.preview?.height, 675)
    }

    func testAddComicNamesItAndSavesTheDocument() {
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tinyPNG = makeTinyPNG()
        defer { try? FileManager.default.removeItem(at: tinyPNG) }
        let model = FlyerMakerModel(folder: folder)
        model.addComic(photoURL: tinyPNG)
        XCTAssertEqual(model.comics.count, 1)
        XCTAssertEqual(model.comics[0].name, "COMIC #1")
        XCTAssertFalse(model.comics[0].photo.isEmpty)
        XCTAssertEqual(model.comics[0].info?.w, 8)
        XCTAssertEqual(model.images.count, 1)
        let loaded = FlyerMakerStore.load(from: folder)
        XCTAssertEqual(loaded?.comics.count, 1)
        model.show.venue = "THE TEST ROOM"
        let reloaded = FlyerMakerStore.load(from: folder)
        XCTAssertEqual(reloaded?.show.venue, "THE TEST ROOM")
    }

    func testMoveComicSwapsAndClamps() {
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = FlyerMakerModel(folder: folder)
        model.comics = [
            FlyerComic(name: "A", photo: "a"),
            FlyerComic(name: "B", photo: "b"),
            FlyerComic(name: "C", photo: "c")
        ]
        let b = model.comics[1].id
        model.moveComic(id: b, by: -1)
        XCTAssertEqual(model.comics.map { $0.name }, ["B", "A", "C"])
        model.moveComic(id: b, by: -1)
        XCTAssertEqual(model.comics.map { $0.name }, ["B", "A", "C"])
        model.moveComic(id: b, by: 5)
        XCTAssertEqual(model.comics.map { $0.name }, ["B", "A", "C"])
        model.moveComic(id: b, by: 1)
        XCTAssertEqual(model.comics.map { $0.name }, ["A", "B", "C"])
    }

    func testRemoveComicDeletesItsPhoto() {
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tinyPNG = makeTinyPNG()
        defer { try? FileManager.default.removeItem(at: tinyPNG) }
        let model = FlyerMakerModel(folder: folder)
        model.addComic(photoURL: tinyPNG)
        let photoURL = FlyerMakerStore.photoURL(named: model.comics[0].photo, in: folder)
        model.removeComic(id: model.comics[0].id)
        XCTAssertTrue(model.comics.isEmpty)
        XCTAssertTrue(model.images.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: photoURL.path))
    }

    func testNinthComicIsRefused() {
        let folder = makeTempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tinyPNG = makeTinyPNG()
        defer { try? FileManager.default.removeItem(at: tinyPNG) }
        let model = FlyerMakerModel(folder: folder)
        for _ in 0..<8 {
            model.addComic(photoURL: tinyPNG)
        }
        XCTAssertEqual(model.comics.count, 8)
        model.addComic(photoURL: tinyPNG)
        XCTAssertEqual(model.comics.count, 8)
        XCTAssertEqual(model.notice, "A flyer can have up to 8 comics.")
    }
}

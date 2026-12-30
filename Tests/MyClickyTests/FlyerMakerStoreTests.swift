import XCTest
import CoreGraphics
@testable import MyClicky

final class FlyerMakerStoreTests: XCTestCase {

    func testDefaultShowCopy() {
        let show = FlyerShow()
        XCTAssertEqual(show.topLine, "LIVE STAND-UP IN SEATTLE")
        XCTAssertEqual(show.titleLine1, "LOCAL COMEDY")
        XCTAssertEqual(show.titleLine2, "SHOWCASE")
        XCTAssertEqual(show.showTime, "7:00\u{2013}8:30 PM")
        XCTAssertEqual(show.doorsTime, "6:30 PM")
        XCTAssertEqual(show.venue, "RICKSHAW LOUNGE")
        XCTAssertEqual(show.city, "SEATTLE")

        let comps = Calendar.current.dateComponents([.year, .month, .day], from: show.date)
        XCTAssertEqual(comps.year, 2027)
        XCTAssertEqual(comps.month, 1)
        XCTAssertEqual(comps.day, 22)

        XCTAssertEqual(FlyerDateText.weekday(FlyerDateText.defaultDate), "FRIDAY")
        XCTAssertEqual(FlyerDateText.monthDay(FlyerDateText.defaultDate), "JAN 22")
        XCTAssertEqual(FlyerDateText.year(FlyerDateText.defaultDate), "2027")
    }

    func testDateFormatting() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        let d1 = calendar.date(from: DateComponents(year: 2027, month: 1, day: 22))!
        XCTAssertEqual(FlyerDateText.weekday(d1), "FRIDAY")
        XCTAssertEqual(FlyerDateText.monthDay(d1), "JAN 22")
        XCTAssertEqual(FlyerDateText.year(d1), "2027")

        let d2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30))!
        XCTAssertEqual(FlyerDateText.weekday(d2), "WEDNESDAY")
        XCTAssertEqual(FlyerDateText.monthDay(d2), "DEC 30")
        XCTAssertEqual(FlyerDateText.year(d2), "2026")

        let d3 = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        XCTAssertEqual(FlyerDateText.weekday(d3), "FRIDAY")
        XCTAssertEqual(FlyerDateText.monthDay(d3), "JAN 1")
        XCTAssertEqual(FlyerDateText.year(d3), "2027")
    }

    func testSaveLoadRoundTrip() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        XCTAssertNil(FlyerMakerStore.load(from: folder))

        var doc = FlyerMakerDocument()
        doc.show.topLine = "CUSTOM TOP"
        doc.show.date = Date(timeIntervalSince1970: 1_800_000_000)
        let comicID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let comic = FlyerComic(
            id: comicID,
            name: "Ann",
            photo: "x.jpg",
            cutout: "x.png",
            info: FlyerCutoutInfo(w: 100, h: 200, fx: 50, fy: 60, fw: 40),
            zoom: 0.8,
            lift: 18,
            usedOriginalPhoto: false
        )
        doc.comics = [comic]

        XCTAssertTrue(FlyerMakerStore.save(doc, to: folder))
        let loaded = FlyerMakerStore.load(from: folder)
        XCTAssertEqual(loaded, doc)

        doc.show.venue = "NEW VENUE"
        XCTAssertTrue(FlyerMakerStore.save(doc, to: folder))
        let reloaded = FlyerMakerStore.load(from: folder)
        XCTAssertEqual(reloaded, doc)
    }

    func testImportPhotoCopiesIntoTheFoldersPhotosDirectory() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        let srcDir = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-src-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: srcDir) }
        try? FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)

        let source = srcDir.appendingPathComponent("source.JPG")
        let bytes: [UInt8] = [1, 2, 3, 4]
        try! Data(bytes).write(to: source)

        let id = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let name = FlyerMakerStore.importPhoto(from: source, id: id, into: folder)
        XCTAssertNotNil(name)
        XCTAssertTrue(name!.hasSuffix(".jpg"))
        XCTAssertFalse(name!.contains("/"))
        XCTAssertEqual(name!, "\(id.uuidString).jpg")

        let dest = FlyerMakerStore.photoURL(named: name!, in: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.path))
        let contents = try! Data(contentsOf: dest)
        XCTAssertEqual(contents, Data(bytes))

        try? FileManager.default.removeItem(at: source)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.path))
    }

    func testWriteCutoutWritesAPNGAndLoadsIt() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        let context = CGContext(
            data: nil,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let image = context.makeImage()!

        let id = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let name = FlyerMakerStore.writeCutout(image, id: id, into: folder)
        XCTAssertNotNil(name)
        XCTAssertTrue(name!.hasSuffix(".png"))

        let url = FlyerMakerStore.cutoutURL(named: name!, in: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        let loaded = FlyerMakerStore.loadImage(at: url)
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.width, 8)
        XCTAssertEqual(loaded?.height, 8)
    }

    func testRemoveFilesDeletesBothPhotoAndCutout() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        let srcDir = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-src-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: srcDir) }
        try? FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        let source = srcDir.appendingPathComponent("source.jpg")
        try! Data([1, 2, 3]).write(to: source)

        let id = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let photoName = FlyerMakerStore.importPhoto(from: source, id: id, into: folder)!

        let context = CGContext(
            data: nil,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let image = context.makeImage()!
        let cutoutName = FlyerMakerStore.writeCutout(image, id: id, into: folder)!

        let photoURL = FlyerMakerStore.photoURL(named: photoName, in: folder)
        let cutoutURL = FlyerMakerStore.cutoutURL(named: cutoutName, in: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: photoURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: cutoutURL.path))

        let comic = FlyerComic(name: "A", photo: photoName, cutout: cutoutName)
        FlyerMakerStore.removeFiles(for: comic, in: folder)

        XCTAssertFalse(FileManager.default.fileExists(atPath: photoURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cutoutURL.path))
    }

    func testDocumentCodableUsesISO8601Dates() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("flyer-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }

        var doc = FlyerMakerDocument()
        doc.show.date = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(FlyerMakerStore.save(doc, to: folder))
        let loaded = FlyerMakerStore.load(from: folder)
        XCTAssertEqual(loaded, doc)
    }
}

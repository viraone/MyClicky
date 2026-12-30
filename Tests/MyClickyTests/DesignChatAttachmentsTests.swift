import AppKit
import XCTest
@testable import MyClicky

final class DesignChatAttachmentsTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        super.setUp()
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    private func pngData() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 20,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        return rep.representation(using: .png, properties: [:])!
    }

    func testMakeDataGivesSizeAndFile() throws {
        let a = try XCTUnwrap(DesignChatAttachments.make(data: pngData(), ext: "png", name: "pic.png", folder: folder))
        XCTAssertEqual(a.width, 40)
        XCTAssertEqual(a.height, 20)
        XCTAssertTrue(FileManager.default.fileExists(atPath: a.url.path))
    }

    func testMakeFromCopiesAndKeepsName() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("shot.png")
        try pngData().write(to: source)
        let a = try XCTUnwrap(DesignChatAttachments.make(from: source, folder: folder))
        XCTAssertEqual(a.name, "shot.png")
        XCTAssertNotEqual(a.url, source)
        XCTAssertEqual(a.width, 40)
    }

    func testTextFileIsRefusedAndNotKept() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent("note.txt")
        try Data("hello".utf8).write(to: source)
        XCTAssertNil(DesignChatAttachments.make(from: source, folder: folder))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["note.txt"])
    }

    func testJpegStartsWithJpegMagic() throws {
        let a = try XCTUnwrap(DesignChatAttachments.make(data: pngData(), ext: "png", name: "pic.png", folder: folder))
        let data = try XCTUnwrap(DesignChatAttachments.jpeg(a, maxSide: 10))
        XCTAssertEqual(Array(data.prefix(2)), [0xFF, 0xD8])
    }

    func testFromPasteboardPngData() {
        let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
        pasteboard.clearContents()
        pasteboard.setData(pngData(), forType: .png)
        let result = DesignChatAttachments.fromPasteboard(pasteboard, folder: folder)
        XCTAssertEqual(result.map(\.name), ["Pasted picture.png"])
        XCTAssertEqual(result.first?.width, 40)
    }
}

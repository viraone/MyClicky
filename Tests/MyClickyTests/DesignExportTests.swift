import XCTest
import ImageIO
@testable import MyClicky

final class DesignExportTests: XCTestCase {

    private func makeDoc() -> DesignDocument {
        var doc = DesignDocument()
        doc.width = 200
        doc.height = 100
        var pages = [DesignPage(), DesignPage()]
        for i in 0..<pages.count {
            var e = DesignElement(kind: .rectangle)
            e.frame = CGRect(x: 10, y: 10, width: 50, height: 40)
            e.fill = .solid(DesignColor(hex: "#FF0000"))
            pages[i].elements = [e]
        }
        doc.pages = pages
        return doc
    }

    func testExportAllFormats() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let doc = makeDoc()
        for format in DesignExportFormat.allCases {
            let url = dir.appendingPathComponent("page0.\(format.rawValue)")
            let ok = DesignExport.export(doc, pageIndex: 0, format: format,
                                          transparent: false, to: url) { _ in nil }
            XCTAssertTrue(ok, "Export failed for \(format.rawValue)")
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            XCTAssertGreaterThan(size, 0, "Empty file for \(format.rawValue)")
        }
    }

    func testFileSignatures() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let doc = makeDoc()
        let data = try exportData(doc, format: .png, dir: dir)
        XCTAssertEqual(Array(data.prefix(2)), [0x89, 0x50])

        let jpg = try exportData(doc, format: .jpg, dir: dir)
        XCTAssertEqual(Array(jpg.prefix(2)), [0xFF, 0xD8])

        let pdf = try exportData(doc, format: .pdf, dir: dir)
        XCTAssertEqual(String(data: pdf.prefix(4), encoding: .utf8), "%PDF")

        let gif = try exportData(doc, format: .gif, dir: dir)
        XCTAssertEqual(String(data: gif.prefix(4), encoding: .utf8), "GIF8")

        let svg = try exportData(doc, format: .svg, dir: dir)
        let text = String(data: svg, encoding: .utf8) ?? ""
        XCTAssertTrue(text.contains("<svg"))
        XCTAssertTrue(text.contains("<rect"))
    }

    func testGifHasTwoFrames() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let data = try exportData(makeDoc(), format: .gif, dir: dir)
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else {
            return XCTFail("Cannot create image source")
        }
        XCTAssertEqual(CGImageSourceGetCount(src), 2)
    }

    func testInvalidPageIndexReturnsFalse() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = dir.appendingPathComponent("bad.png")
        let ok = DesignExport.export(makeDoc(), pageIndex: 5, format: .png,
                                      transparent: false, to: url) { _ in nil }
        XCTAssertFalse(ok)
    }

    func testAlignSingleElement() {
        var page = DesignPage()
        var e = DesignElement(kind: .rectangle)
        e.frame = CGRect(x: 50, y: 30, width: 40, height: 20)
        page.elements = [e]

        DesignArrange.align([e.id], .left, pageSize: CGSize(width: 200, height: 100), in: &page)
        XCTAssertEqual(page.elements[0].frame.origin.x, 0, accuracy: 0.01)

        DesignArrange.align([e.id], .top, pageSize: CGSize(width: 200, height: 100), in: &page)
        XCTAssertEqual(page.elements[0].frame.origin.y, 0, accuracy: 0.01)

        DesignArrange.align([e.id], .right, pageSize: CGSize(width: 200, height: 100), in: &page)
        XCTAssertEqual(page.elements[0].frame.origin.x + page.elements[0].frame.width, 200, accuracy: 0.01)
    }

    func testPasteStyleKeepsTextString() {
        var page = DesignPage()
        var src = DesignElement(kind: .text)
        src.text.string = "Hello"
        src.fill = .solid(DesignColor(hex: "#FF0000"))
        var dst = DesignElement(kind: .text)
        dst.text.string = "World"
        page.elements = [src, dst]

        DesignArrange.pasteStyle(from: src, to: [dst.id], in: &page)
        XCTAssertEqual(page.elements[1].text.string, "World")
    }

    private func exportData(_ doc: DesignDocument, format: DesignExportFormat, dir: URL) throws -> Data {
        let url = dir.appendingPathComponent("test.\(format.rawValue)")
        let ok = DesignExport.export(doc, pageIndex: 0, format: format,
                                      transparent: false, to: url) { _ in nil }
        XCTAssertTrue(ok)
        return try Data(contentsOf: url)
    }
}

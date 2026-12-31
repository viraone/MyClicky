import XCTest
@testable import MyClicky

final class DesignReflowTests: XCTestCase {

    private func makePage() -> DesignPage {
        var page = DesignPage()
        var a = DesignElement(kind: .rectangle)
        a.x = 0; a.y = 800; a.width = 1000; a.height = 200
        var b = DesignElement(kind: .rectangle)
        b.x = 100; b.y = 100; b.width = 200; b.height = 200
        var c = DesignElement(kind: .rectangle)
        c.x = 600; c.y = 150; c.width = 200; c.height = 100
        var d = DesignElement(kind: .rectangle)
        d.x = 400; d.y = 400; d.width = 200; d.height = 200
        page.elements = [a, b, c, d]
        return page
    }

    func testBands() {
        let page = makePage()
        let result = DesignReflow.bands(page.elements, page: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(result, [[1, 2], [3], [0]])
    }

    func testReflowTo1000x2000() {
        let page = makePage()
        let result = DesignReflow.reflow(page, from: CGSize(width: 1000, height: 1000), to: CGSize(width: 1000, height: 2000))
        XCTAssertEqual(result.elements[1].x, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].y, 350, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].width, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].height, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[2].x, 600, accuracy: 0.01)
        XCTAssertEqual(result.elements[2].y, 400, accuracy: 0.01)
        XCTAssertEqual(result.elements[2].width, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[2].height, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].x, 400, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].y, 900, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].width, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].height, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].x, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].y, 1800, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].width, 1000, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].height, 200, accuracy: 0.01)
    }

    func testReflowTo500x500() {
        let page = makePage()
        let result = DesignReflow.reflow(page, from: CGSize(width: 1000, height: 1000), to: CGSize(width: 500, height: 500))
        XCTAssertEqual(result.elements[1].x, 50, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].y, 50, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].width, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].height, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].x, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].y, 200, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].width, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[3].height, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].x, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].y, 400, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].width, 500, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].height, 100, accuracy: 0.01)
    }

    func testReflowTo2000x1000() {
        let page = makePage()
        let result = DesignReflow.reflow(page, from: CGSize(width: 1000, height: 1000), to: CGSize(width: 2000, height: 1000))
        XCTAssertEqual(result.elements[1].x, 600, accuracy: 0.01)
        XCTAssertEqual(result.elements[1].y, 100, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].x, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].width, 2000, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].y, 800, accuracy: 0.01)
    }

    func testBottomBarStaysFullWidthWhenShrunk() {
        let result = DesignReflow.reflow(makePage(), from: CGSize(width: 1000, height: 1000), to: CGSize(width: 1000, height: 500))
        XCTAssertEqual(result.elements[0].x, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].width, 1000, accuracy: 0.01)
        XCTAssertEqual(result.elements[0].y, 400, accuracy: 0.01)
    }

    func testReflowWithFullPageImage() {
        var page = makePage()
        var img = DesignElement(kind: .image)
        img.x = 0; img.y = 0; img.width = 1000; img.height = 1000
        page.elements.append(img)
        let result = DesignReflow.reflow(page, from: CGSize(width: 1000, height: 1000), to: CGSize(width: 500, height: 2000))
        XCTAssertEqual(result.elements[4].x, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[4].y, 0, accuracy: 0.01)
        XCTAssertEqual(result.elements[4].width, 500, accuracy: 0.01)
        XCTAssertEqual(result.elements[4].height, 2000, accuracy: 0.01)
        let resultBands = DesignReflow.bands(page.elements, page: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(resultBands, [[1, 2], [3], [0]])
    }

    func testDocument() {
        var doc = DesignDocument()
        doc.name = "Show"
        doc.width = 1000
        doc.height = 1000
        doc.pages = [makePage()]
        let originalId = doc.id
        let result = DesignReflow.document(doc, for: .story)
        XCTAssertEqual(result.name, "Show – Story")
        XCTAssertEqual(result.width, 1080, accuracy: 0.01)
        XCTAssertEqual(result.height, 1920, accuracy: 0.01)
        XCTAssertNotEqual(result.id, originalId)
    }
}

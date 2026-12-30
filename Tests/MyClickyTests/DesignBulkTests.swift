import XCTest
@testable import MyClicky

final class DesignBulkTests: XCTestCase {
    func testQuotedCSVFields() {
        let rows = DesignBulk.parseCSV("name,note\r\n\"Lee, Sam\",\"says \"\"hi\"\"\"\r\nAlex,plain\r\n")
        XCTAssertEqual(rows, [["name": "Lee, Sam", "note": "says \"hi\""], ["name": "Alex", "note": "plain"]])
    }

    func testEveryRowMakesItsOwnPage() {
        var text = DesignElement(kind: .text)
        text.text.string = "Hi {{name}}"
        var doc = DesignDocument()
        doc.pages[0].elements = [text]
        XCTAssertEqual(DesignBulk.placeholders(in: doc), ["name"])
        let out = DesignBulk.apply(doc, rows: [["name": "A"], ["name": "B"]])
        XCTAssertEqual(out.pages.map { $0.elements[0].text.string }, ["Hi A", "Hi B"])
    }
}

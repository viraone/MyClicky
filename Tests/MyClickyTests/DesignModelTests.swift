import XCTest
@testable import MyClicky

final class DesignModelTests: XCTestCase {
    func testDesignColorHexRoundTrip() {
        let color = DesignColor(hex: "#FF8000")
        XCTAssertEqual(color.hex, "#FF8000")
        XCTAssertEqual(color.r, 1, accuracy: 0.0001)
    }

    func testUnparsableDesignColorIsBlack() {
        XCTAssertEqual(DesignColor(hex: "nope"), .black)
    }

    func testDesignDocumentRoundTripsEveryElementKind() throws {
        var document = DesignDocument()
        document.pages[0].elements = DesignElementKind.allCases.map { DesignElement(kind: $0) }

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let data = try encoder.encode(document)
        let decoded = try decoder.decode(DesignDocument.self, from: data)

        XCTAssertEqual(decoded, document)
    }

    func testBlankStoryDocument() {
        let document = DesignDocument.blank(.story)
        XCTAssertEqual(document.width, 1080)
        XCTAssertEqual(document.height, 1920)
        XCTAssertEqual(document.pages.count, 1)
    }

    func testNewImageScalesDownToFitPage() {
        let element = DesignElement.newImage(
            file: "a",
            natural: CGSize(width: 4000, height: 2000),
            page: CGSize(width: 1000, height: 1000)
        )

        XCTAssertEqual(element.width, 700, accuracy: 0.0001)
        XCTAssertEqual(element.height, 350, accuracy: 0.0001)
        XCTAssertEqual(element.x, 150, accuracy: 0.0001)
        XCTAssertEqual(element.y, 325, accuracy: 0.0001)
    }

    func testNewImageDoesNotScaleUp() {
        let element = DesignElement.newImage(
            file: "a",
            natural: CGSize(width: 100, height: 100),
            page: CGSize(width: 1000, height: 1000)
        )

        XCTAssertEqual(element.width, 100, accuracy: 0.0001)
        XCTAssertEqual(element.height, 100, accuracy: 0.0001)
        XCTAssertEqual(element.x, 450, accuracy: 0.0001)
        XCTAssertEqual(element.y, 450, accuracy: 0.0001)
    }
}

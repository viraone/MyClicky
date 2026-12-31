import XCTest
import CoreGraphics
import AppKit
@testable import MyClicky

final class CapturePrivacyScanTests: XCTestCase {
    private func matchedSubstrings(in line: String) -> [String] {
        CapturePrivacyScan.privateRanges(in: line).map { String(line[$0]) }
    }

    func testEmail() {
        XCTAssertEqual(matchedSubstrings(in: "Email jo@example.com today"), ["jo@example.com"])
    }

    func testPhone() {
        XCTAssertEqual(matchedSubstrings(in: "Call (206) 555-0134 now"), ["(206) 555-0134"])
    }

    func testAPIKey() {
        XCTAssertEqual(matchedSubstrings(in: "Key: sk-abcdefghij1234567890"), ["sk-abcdefghij1234567890"])
    }

    func testSSN() {
        XCTAssertEqual(matchedSubstrings(in: "SSN 123-45-6789"), ["123-45-6789"])
    }

    func testCardNumberLuhnPass() {
        XCTAssertEqual(matchedSubstrings(in: "Card 4242 4242 4242 4242"), ["4242 4242 4242 4242"])
    }

    func testCardNumberLuhnFail() {
        XCTAssertEqual(matchedSubstrings(in: "Order 1234 5678 9012 3456"), [])
    }

    func testStreetAddress() {
        XCTAssertEqual(matchedSubstrings(in: "Ship to 123 Main Street"), ["123 Main Street"])
    }

    func testPasswordLabel() {
        XCTAssertEqual(matchedSubstrings(in: "password: hunter2pass"), ["hunter2pass"])
    }

    func testTimeNotMatched() {
        XCTAssertEqual(matchedSubstrings(in: "Meet me at 7:00 on Jan 22 2027"), [])
    }

    func testTimeRangeNotMatched() {
        XCTAssertEqual(matchedSubstrings(in: "Show runs 7:00-8:30 PM, doors 6:30"), [])
    }

    func testNormalizedRect() {
        let input = CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
        let result = CapturePrivacyScan.normalizedRect(fromVision: input)
        XCTAssertEqual(result.origin.x, 0.25, accuracy: 0.001)
        XCTAssertEqual(result.origin.y, 0.25, accuracy: 0.001)
        XCTAssertEqual(result.width, 0.5, accuracy: 0.001)
        XCTAssertEqual(result.height, 0.25, accuracy: 0.001)
    }

    func testPrivateRectsFromImage() async throws {
        let width = 1200
        let height = 300
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let nsContext = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 72),
            .foregroundColor: NSColor.black,
        ]
        let text = NSAttributedString(string: "Contact jo@example.com", attributes: attrs)
        text.draw(at: NSPoint(x: 40, y: 110))

        NSGraphicsContext.restoreGraphicsState()

        guard let image = context.makeImage() else {
            XCTFail("Failed to create image")
            return
        }

        let rects = await CapturePrivacyScan.privateRects(in: image)
        XCTAssertEqual(rects.count, 1)
        if let rect = rects.first {
            XCTAssertGreaterThan(rect.minX, 0.2)
            XCTAssertLessThan(rect.width, 0.8)
        }
    }
}

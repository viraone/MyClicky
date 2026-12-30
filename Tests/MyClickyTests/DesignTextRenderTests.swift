import XCTest
@testable import MyClicky

final class DesignTextRenderTests: XCTestCase {
    /// Counts pixels that are clearly red, to prove the text colour reaches the picture.
    private func redPixels(_ image: CGImage) -> Int {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        data.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                                bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return stride(from: 0, to: data.count, by: 4).filter { data[$0] > 200 && data[$0 + 1] < 60 }.count
    }

    func testStraightAndCurvedTextAreDrawnInTheirColor() throws {
        for curve in [0.0, 90.0] {
            var element = DesignElement(kind: .text)
            element.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
            element.text.string = "HELLO"
            element.text.size = 80
            element.text.color = DesignColor(hex: "#FF0000")
            element.text.curve = curve
            var page = DesignPage()
            page.elements = [element]
            let image = try XCTUnwrap(DesignRenderer.render(page: page, size: CGSize(width: 400, height: 200)))
            XCTAssertGreaterThan(redPixels(image), 500, "curve \(curve)")
        }
    }
}

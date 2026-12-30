import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import MyClicky

final class FlyerCutoutTests: XCTestCase {

    func testMissingFileReturnsNil() {
        XCTAssertNil(FlyerCutout.run(photoURL: URL(fileURLWithPath: "/tmp/does-not-exist-\(UUID().uuidString).png")))
    }

    func testPlainImageHasNoPersonSoItFallsBackToTheOriginal() {
        let width = 64
        let height = 80
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!

        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(UUID().uuidString).png")
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        guard let destination = CGImageDestinationCreateWithURL(tempURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            XCTFail("Failed to create image destination")
            return
        }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)

        guard let outcome = FlyerCutout.run(photoURL: tempURL) else {
            XCTFail("FlyerCutout.run returned nil")
            return
        }

        XCTAssertFalse(outcome.foundPerson)
        XCTAssertFalse(outcome.foundFace)
        XCTAssertEqual(outcome.image.width, 64)
        XCTAssertEqual(outcome.image.height, 80)
        XCTAssertEqual(outcome.info, FlyerCutoutInfo.faceFallback(w: 64, h: 80))
        XCTAssertEqual(outcome.info.fx, 32)
        XCTAssertEqual(outcome.info.fy, 24)
        XCTAssertEqual(outcome.info.fw, 25.6)
    }

    func testWidestFaceBoxFromFileReturnsNilWhenNoFace() {
        let width = 32
        let height = 32
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!

        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(UUID().uuidString).png")
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        guard let destination = CGImageDestinationCreateWithURL(tempURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            XCTFail("Failed to create image destination")
            return
        }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)

        XCTAssertNil(FlyerCutout.widestFaceBox(inFileAt: tempURL))
    }
}

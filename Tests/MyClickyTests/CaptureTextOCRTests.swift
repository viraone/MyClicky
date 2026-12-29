import AppKit
import XCTest
import UniformTypeIdentifiers
@testable import MyClicky

@MainActor final class CaptureTextOCRTests: XCTestCase {
    func testRecognizesDrawnTextInImage() async throws {
        let width = 500
        let height = 160
        let bitmapRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmapRep)

        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        let font = NSFont.systemFont(ofSize: 48, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let string = "HELLO PEEKY"
        string.draw(at: NSPoint(x: 20, y: 50), withAttributes: attributes)

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(bitmapRep)

        let text = await CaptureTextOCR.recognizeText(in: image)
        XCTAssertTrue(text.uppercased().contains("HELLO"))
        XCTAssertTrue(text.uppercased().contains("PEEKY"))
    }

    func testDragProviderRegistersImageAndFileURL() {
        let width = 40
        let height = 40
        let bitmapRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmapRep)

        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(bitmapRep)

        let provider = CaptureDragProvider.itemProvider(image: image, url: nil, preferImagePixels: true, attachmentKind: .capture)

        XCTAssertTrue(provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier))
        XCTAssertTrue(provider.canLoadObject(ofClass: NSImage.self))
    }
}

import XCTest
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import MyClicky

final class ShowAndTellGuideTests: XCTestCase {
    func testCaptionsBasic() {
        let result = ShowAndTellGuide.captions(
            heard: ["open the menu", "open the menu now press save"],
            final: "open the menu now press save then you are done"
        )
        XCTAssertEqual(result, ["open the menu", "now press save then you are done"])
    }

    func testCaptionsEmptyHeard() {
        let result = ShowAndTellGuide.captions(heard: ["", ""], final: "")
        XCTAssertEqual(result, ["Click here.", "Click here."])
    }

    func testCaptionsNoSteps() {
        let result = ShowAndTellGuide.captions(heard: [], final: "hello")
        XCTAssertEqual(result, [])
    }

    func testHTMLEscapes() {
        let result = ShowAndTellGuide.html(title: "A <b> & \"c\"", captions: [], images: [])
        XCTAssertTrue(result.contains("A &lt;b&gt; &amp; &quot;c&quot;"))
    }

    func testMarkdown() {
        let result = ShowAndTellGuide.markdown(title: "T", captions: ["Hi"], images: ["step-01.png"])
        XCTAssertEqual(result, "# T\n\n## Step 1\n\nHi\n\n![Step 1](step-01.png)\n")
    }

    func testWrite() throws {
        let pngData = try makeWhitePNG(width: 100, height: 80)
        let steps = [
            ShowAndTellStep(png: pngData, point: CGPoint(x: 0.5, y: 0.5), heard: "one"),
            ShowAndTellStep(png: pngData, point: CGPoint(x: 0.5, y: 0.5), heard: "one two")
        ]
        let tempFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let url = try ShowAndTellGuide.write(
            steps: steps,
            final: "one two",
            to: tempFolder,
            title: "Test"
        )
        XCTAssertEqual(url.lastPathComponent, "guide.html")
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempFolder.appendingPathComponent("step-01.png").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempFolder.appendingPathComponent("step-02.png").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempFolder.appendingPathComponent("guide.html").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempFolder.appendingPathComponent("guide.md").path))
        try FileManager.default.removeItem(at: tempFolder)
    }

    func testMarkedInvalidData() {
        XCTAssertNil(ShowAndTellGuide.marked(png: Data([1, 2, 3]), at: .zero))
    }

    private func makeWhitePNG(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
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
        let image = context.makeImage()!
        let mutableData = NSMutableData()
        let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        return mutableData as Data
    }
}

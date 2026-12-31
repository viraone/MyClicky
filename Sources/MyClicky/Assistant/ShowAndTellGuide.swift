import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// One click of a recorded walkthrough.
struct ShowAndTellStep: Sendable {
    var png: Data          // the screen just as the click happened
    var point: CGPoint     // where, 0...1, origin top-left
    var heard: String      // everything said up to this click
}

/// Turns recorded clicks and speech into a step-by-step guide.
enum ShowAndTellGuide {
    static func captions(heard: [String], final: String) -> [String] {
        let words = final.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" }).map(String.init)
        let n = heard.count
        guard n > 0 else { return [] }
        var result: [String] = []
        var previous = 0
        for i in 0..<n {
            let count = heard[i].split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" }).count
            let end: Int
            if i == n - 1 {
                end = words.count
            } else {
                end = min(words.count, max(previous, count))
            }
            let caption: String
            if previous < end {
                caption = words[previous..<end].joined(separator: " ")
            } else {
                caption = "Click here."
            }
            result.append(caption)
            previous = end
        }
        return result
    }

    static func marked(png: Data, at point: CGPoint) -> Data? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let center = CGPoint(x: point.x * CGFloat(width), y: (1 - point.y) * CGFloat(height))
        let radius = max(14, CGFloat(width) * 0.012)
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 0.25))
        context.fillEllipse(in: rect)
        context.setStrokeColor(CGColor(red: 1, green: 0.15, blue: 0.15, alpha: 1))
        context.setLineWidth(radius * 0.25)
        context.strokeEllipse(in: rect)
        guard let markedImage = context.makeImage() else { return nil }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, markedImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }

    static func html(title: String, captions: [String], images: [String]) -> String {
        var out = "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n"
        out += "<style>\n"
        out += "body { max-width: 900px; margin: 0 auto; font-family: system-ui, sans-serif; }\n"
        out += "img { width: 100%; border: 1px solid #ccc; }\n"
        out += "</style>\n</head>\n<body>\n"
        out += "<h1>\(escapeHTML(title))</h1>\n"
        for i in 0..<captions.count {
            out += "<h2>Step \(i + 1)</h2>\n"
            out += "<p>\(escapeHTML(captions[i]))</p>\n"
            out += "<img src=\"\(images[i])\" alt=\"Step \(i + 1)\">\n"
        }
        out += "</body>\n</html>\n"
        return out
    }

    static func markdown(title: String, captions: [String], images: [String]) -> String {
        var out = "# \(title)\n"
        for i in 0..<captions.count {
            out += "\n## Step \(i + 1)\n\n\(captions[i])\n\n![Step \(i + 1)](\(images[i]))\n"
        }
        return out
    }

    static func write(steps: [ShowAndTellStep], final: String, to folder: URL, title: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let heardStrings = steps.map(\.heard)
        let captions = captions(heard: heardStrings, final: final)
        var imageNames: [String] = []
        for (i, step) in steps.enumerated() {
            let name = String(format: "step-%02d.png", i + 1)
            let data = marked(png: step.png, at: step.point) ?? step.png
            try data.write(to: folder.appendingPathComponent(name))
            imageNames.append(name)
        }
        let htmlContent = html(title: title, captions: captions, images: imageNames)
        try htmlContent.write(to: folder.appendingPathComponent("guide.html"), atomically: true, encoding: .utf8)
        let mdContent = markdown(title: title, captions: captions, images: imageNames)
        try mdContent.write(to: folder.appendingPathComponent("guide.md"), atomically: true, encoding: .utf8)
        return folder.appendingPathComponent("guide.html")
    }

    private static func escapeHTML(_ s: String) -> String {
        var result = s
        result = result.replacingOccurrences(of: "&", with: "&amp;")
        result = result.replacingOccurrences(of: "<", with: "&lt;")
        result = result.replacingOccurrences(of: ">", with: "&gt;")
        result = result.replacingOccurrences(of: "\"", with: "&quot;")
        return result
    }
}

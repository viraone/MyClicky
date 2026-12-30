import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Apple's on-device subject lift and face finder, ported from cutout.swift.
enum FlyerCutout {
    struct Outcome {
        let image: CGImage        // the cutout, or the original photo when no person is found
        let info: FlyerCutoutInfo // pixel size of `image`; face box y-down from the top
        let foundPerson: Bool
        let foundFace: Bool
    }

    /// Synchronous and heavy — call it off the main thread.
    static func run(photoURL: URL) -> Outcome? {
        // loadImage applies the photo's EXIF rotation, so a sideways iPhone file stays upright.
        guard let original = FlyerMakerStore.loadImage(at: photoURL) else {
            return nil
        }

        let fallbackOutcome = Outcome(
            image: original,
            info: .faceFallback(w: Double(original.width), h: Double(original.height)),
            foundPerson: false,
            foundFace: false
        )

        let handler = VNImageRequestHandler(url: photoURL, options: [:])
        let lift = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([lift])
        } catch {
            return fallbackOutcome
        }

        guard let observation = lift.results?.first, !observation.allInstances.isEmpty else {
            return fallbackOutcome
        }

        guard let buffer = try? observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: true) else {
            return fallbackOutcome
        }

        let ci = CIImage(cvPixelBuffer: buffer)
        let context = CIContext(options: nil)
        guard let cutout = context.createCGImage(ci, from: ci.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else {
            return fallbackOutcome
        }

        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("peeky-flyer-cutout-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: temp) }
        if let destination = CGImageDestinationCreateWithURL(temp as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, cutout, nil)
            CGImageDestinationFinalize(destination)
        }
        let box = widestFaceBox(inFileAt: temp)
        let info: FlyerCutoutInfo
        if let box = box {
            info = FlyerCutoutInfo(
                w: Double(cutout.width),
                h: Double(cutout.height),
                fx: Double(box.midX) * Double(cutout.width),
                fy: (1.0 - Double(box.midY)) * Double(cutout.height),
                fw: Double(box.width) * Double(cutout.width)
            )
        } else {
            info = .faceFallback(w: Double(cutout.width), h: Double(cutout.height))
        }

        return Outcome(
            image: cutout,
            info: info,
            foundPerson: true,
            foundFace: box != nil
        )
    }

    /// Widest face box, in Vision-normalised coordinates (bottom-left origin),
    /// found by reading the PNG at `url` (the URL reader matches cutout.swift).
    static func widestFaceBox(inFileAt url: URL) -> CGRect? {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(url: url, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        let boxes = (request.results ?? []).map { $0.boundingBox }
        return boxes.max(by: { $0.width < $1.width })
    }
}

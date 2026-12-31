import Foundation
import CoreGraphics
import AVFoundation
import CoreVideo

/// Turns one design page into a short MP4 where the parts fade and slide in, top to bottom.
enum DesignVideoExport {
    static let stagger = 0.35   // seconds between one strip of the page and the next
    static let fade = 0.6       // seconds one strip takes to arrive
    static let slide = 60.0     // how far below its place a strip starts

    /// When every strip has arrived.
    static func settled(page: DesignPage, size: CGSize) -> Double {
        let n = DesignReflow.bands(page.elements, page: size).count
        if n == 0 { return 0 }
        return Double(n - 1) * stagger + fade
    }

    /// The page as it looks `time` seconds in.
    static func frame(page: DesignPage, size: CGSize, time: Double) -> DesignPage {
        let bands = DesignReflow.bands(page.elements, page: size)
        var elementToBand: [Int: Int] = [:]
        for (b, band) in bands.enumerated() {
            for idx in band {
                elementToBand[idx] = b
            }
        }
        var result = page
        for i in 0..<result.elements.count {
            guard let b = elementToBand[i] else { continue }
            let p = min(1.0, max(0.0, (time - Double(b) * stagger) / fade))
            let ease = 1 - pow(1 - p, 3)
            result.elements[i].opacity = page.elements[i].opacity * ease
            result.elements[i].y = page.elements[i].y + (1 - ease) * slide
        }
        return result
    }

    /// Blocking: call it off the main thread. `duration` nil means max(4, settled + 2.5).
    static func export(page: DesignPage, size: CGSize, to url: URL, duration: Double? = nil, fps: Int = 30, loader: DesignRenderer.ImageLoader) -> Bool {
        let width = Int(size.width) / 2 * 2
        let height = Int(size.height) / 2 * 2
        guard width >= 2, height >= 2, fps >= 1 else { return false }

        try? FileManager.default.removeItem(at: url)

        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }

        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )

        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)

        let settledTime = settled(page: page, size: size)
        let total = max(1, Int((duration ?? max(4, settledTime + 2.5)) * Double(fps)))

        var cachedImage: CGImage? = nil
        var didCache = false

        for i in 0..<total {
            let t = Double(i) / Double(fps)
            let image: CGImage?
            if t >= settledTime {
                if !didCache {
                    cachedImage = DesignRenderer.render(page: page, size: size, scale: 1, transparent: false, loader: loader)
                    didCache = true
                }
                image = cachedImage
            } else {
                image = DesignRenderer.render(page: frame(page: page, size: size, time: t), size: size, scale: 1, transparent: false, loader: loader)
            }

            var buffer: CVPixelBuffer? = nil
            let status = CVPixelBufferCreate(
                kCFAllocatorDefault,
                width, height,
                kCVPixelFormatType_32BGRA,
                nil,
                &buffer
            )
            guard status == kCVReturnSuccess, let pixelBuffer = buffer else { return false }

            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            if let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) {
                let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
                guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let ctx = CGContext(
                        data: baseAddress,
                        width: width,
                        height: height,
                        bitsPerComponent: 8,
                        bytesPerRow: bytesPerRow,
                        space: colorSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                      ) else {
                    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
                    return false
                }
                ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
                if let image = image {
                    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                }
            }
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { return false }
                Thread.sleep(forTimeInterval: 0.01)
            }

            let ok = adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
            if !ok { return false }
        }

        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(total), timescale: CMTimeScale(fps)))

        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting {
            semaphore.signal()
        }
        semaphore.wait()

        return writer.status == .completed
    }
}

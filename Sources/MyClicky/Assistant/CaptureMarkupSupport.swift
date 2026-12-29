import AppKit
import CoreImage

enum CaptureRedactMode: String, Codable, Equatable, CaseIterable {
    case blur
    case solid

    var label: String {
        switch self {
        case .blur:
            return "Blur"
        case .solid:
            return "Solid"
        }
    }

    var symbol: String {
        switch self {
        case .blur:
            return "eye.slash"
        case .solid:
            return "rectangle.fill"
        }
    }
}

struct CaptureMarkupHistory<State: Equatable> {
    private(set) var past: [State] = []
    private(set) var future: [State] = []
    let limit: Int

    init(limit: Int = 50) {
        self.limit = limit
    }

    var canUndo: Bool {
        !past.isEmpty
    }

    var canRedo: Bool {
        !future.isEmpty
    }

    mutating func record(previous: State, current: State) {
        if previous == current {
            return
        }
        past.append(previous)
        if past.count > limit {
            past.removeFirst(past.count - limit)
        }
        future.removeAll()
    }

    mutating func undo(current: State) -> State? {
        guard let previous = past.popLast() else {
            return nil
        }
        future.append(current)
        return previous
    }

    mutating func redo(current: State) -> State? {
        guard let next = future.popLast() else {
            return nil
        }
        past.append(current)
        return next
    }

    mutating func reset() {
        past.removeAll()
        future.removeAll()
    }
}

enum CaptureCropMath {
    static let full = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func clamped(_ rect: CGRect, minimumSize: CGFloat = 0.02) -> CGRect {
        let minX = min(max(rect.minX, 0), 1 - minimumSize)
        let minY = min(max(rect.minY, 0), 1 - minimumSize)
        let maxX = min(max(rect.maxX, minX + minimumSize), 1)
        let maxY = min(max(rect.maxY, minY + minimumSize), 1)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    static func cropCGImage(_ source: CGImage, normalizedRect: CGRect) -> CGImage? {
        let r = clamped(normalizedRect)
        if r == full {
            return source
        }
        let x = floor(r.minX * CGFloat(source.width))
        let y = floor(r.minY * CGFloat(source.height))
        let w = max(1, floor(r.width * CGFloat(source.width)))
        let h = max(1, floor(r.height * CGFloat(source.height)))
        let pixelRect = CGRect(x: x, y: y, width: w, height: h)
        return source.cropping(to: pixelRect)
    }

    static func remapPoint(_ point: CGPoint, intoCrop crop: CGRect) -> CGPoint {
        CGPoint(
            x: (point.x - crop.minX) / max(0.0001, crop.width),
            y: (point.y - crop.minY) / max(0.0001, crop.height)
        )
    }
}

enum CaptureRedactRenderer {
    private static let ciContext = CIContext(options: nil)

    static func pixelBlockSize(width: CGFloat, height: CGFloat) -> CGFloat {
        max(24, min(width, height))
    }

    static func pixellatedCGImage(from source: CGImage, normalizedRect: CGRect) -> CGImage? {
        let r = CaptureCropMath.clamped(normalizedRect)
        let x = floor(r.minX * CGFloat(source.width))
        let y = floor(r.minY * CGFloat(source.height))
        let w = max(1, floor(r.width * CGFloat(source.width)))
        let h = max(1, floor(r.height * CGFloat(source.height)))
        let topLeftPixelRect = CGRect(x: x, y: y, width: w, height: h)
        guard let cropped = source.cropping(to: topLeftPixelRect) else {
            return nil
        }
        let ciImage = CIImage(cgImage: cropped)
        let clamped = ciImage.clampedToExtent()
        let inputScale = Double(pixelBlockSize(width: CGFloat(cropped.width), height: CGFloat(cropped.height)))
        guard let filter = CIFilter(name: "CIPixellate") else {
            return nil
        }
        filter.setValue(clamped, forKey: kCIInputImageKey)
        filter.setValue(inputScale, forKey: kCIInputScaleKey)
        guard let output = filter.outputImage else {
            return nil
        }
        let croppedExtent = ciImage.extent
        let croppedOutput = output.cropped(to: croppedExtent)
        return ciContext.createCGImage(croppedOutput, from: croppedExtent)
    }
}

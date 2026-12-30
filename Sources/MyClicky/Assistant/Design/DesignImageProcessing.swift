import CoreImage
import Vision
import CoreGraphics
import Foundation

enum DesignImageProcessing {
    static let context = CIContext()
    private static let cache = NSCache<NSString, CGImage>()

    static func needsProcessing(_ s: DesignImageStyle) -> Bool {
        s.brightness != 0 || s.contrast != 1 || s.saturation != 1
            || s.warmth != 0 || s.blur != 0 || s.filter != .none || s.removeBackground
    }

    static func process(_ image: CGImage, style s: DesignImageStyle, cacheKey: String) -> CGImage {
        guard needsProcessing(s) else { return image }
        let key = "\(cacheKey)|\(s.brightness)|\(s.contrast)|\(s.saturation)|\(s.warmth)|\(s.blur)|\(s.filter.rawValue)|\(s.removeBackground)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        var ci = CIImage(cgImage: image)
        let extent = ci.extent
        if s.removeBackground, let bg = removedBackground(image) {
            ci = CIImage(cgImage: bg)
        }
        let controls = CIFilter(name: "CIColorControls")!
        controls.setValue(ci, forKey: kCIInputImageKey)
        controls.setValue(s.brightness * 0.5, forKey: kCIInputBrightnessKey)
        controls.setValue(s.contrast, forKey: kCIInputContrastKey)
        controls.setValue(s.saturation, forKey: kCIInputSaturationKey)
        ci = controls.outputImage!
        let temp = CIFilter(name: "CITemperatureAndTint")!
        temp.setValue(ci, forKey: kCIInputImageKey)
        temp.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
        temp.setValue(CIVector(x: 6500 - s.warmth * 2500, y: 0), forKey: "inputTargetNeutral")
        ci = temp.outputImage!
        switch s.filter {
        case .none: break
        case .mono:
            let f = CIFilter(name: "CIPhotoEffectMono")!
            f.setValue(ci, forKey: kCIInputImageKey)
            ci = f.outputImage!
        case .sepia:
            let f = CIFilter(name: "CISepiaTone")!
            f.setValue(ci, forKey: kCIInputImageKey)
            f.setValue(0.9, forKey: kCIInputIntensityKey)
            ci = f.outputImage!
        case .vivid:
            let f = CIFilter(name: "CIVibrance")!
            f.setValue(ci, forKey: kCIInputImageKey)
            f.setValue(0.8, forKey: "inputAmount")
            ci = f.outputImage!
        case .fade:
            let f = CIFilter(name: "CIPhotoEffectFade")!
            f.setValue(ci, forKey: kCIInputImageKey)
            ci = f.outputImage!
        case .noir:
            let f = CIFilter(name: "CIPhotoEffectNoir")!
            f.setValue(ci, forKey: kCIInputImageKey)
            ci = f.outputImage!
        }
        if s.blur > 0 {
            let b = CIFilter(name: "CIGaussianBlur")!
            b.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
            b.setValue(s.blur, forKey: kCIInputRadiusKey)
            ci = b.outputImage!.cropped(to: extent)
        }
        guard let result = context.createCGImage(ci, from: extent) else { return image }
        cache.setObject(result, forKey: key)
        return result
    }

    static func removedBackground(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        do {
            try handler.perform([request])
            guard let result = request.results?.first else { return nil }
            let buffer = try result.generateMaskedImage(
                ofInstances: result.allInstances,
                from: handler,
                croppedToInstancesExtent: false
            )
            let ci = CIImage(cvPixelBuffer: buffer)
            return context.createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }
}

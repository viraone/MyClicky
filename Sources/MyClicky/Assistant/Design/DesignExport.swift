import AppKit
import ImageIO
import UniformTypeIdentifiers

enum DesignExportFormat: String, CaseIterable, Identifiable {
    case png, jpg, pdf, svg, gif
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}

enum DesignExport {
    static func export(_ doc: DesignDocument, pageIndex: Int, format: DesignExportFormat, transparent: Bool, to url: URL, loader: DesignRenderer.ImageLoader) -> Bool {
        guard pageIndex >= 0, pageIndex < doc.pages.count else { return false }
        let page = doc.pages[pageIndex]
        let size = doc.size
        switch format {
        case .png:
            guard let img = DesignRenderer.render(page: page, size: size, scale: 1, transparent: transparent, loader: loader) else { return false }
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
            CGImageDestinationAddImage(dest, img, nil)
            return CGImageDestinationFinalize(dest)
        case .jpg:
            guard let img = DesignRenderer.render(page: page, size: size, scale: 1, transparent: false, loader: loader) else { return false }
            let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.draw(img, in: CGRect(origin: .zero, size: size))
            guard let flat = ctx.makeImage() else { return false }
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
            CGImageDestinationAddImage(dest, flat, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
            return CGImageDestinationFinalize(dest)
        case .pdf:
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return false }
            for p in doc.pages {
                let s = doc.size
                ctx.beginPDFPage(nil)
                ctx.saveGState()
                ctx.translateBy(x: 0, y: s.height)
                ctx.scaleBy(x: 1, y: -1)
                DesignRenderer.draw(page: p, size: s, in: ctx, transparent: transparent, loader: loader)
                ctx.restoreGState()
                ctx.endPDFPage()
            }
            ctx.closePDF()
            return true
        case .gif:
            var frames: [CGImage] = []
            for p in doc.pages {
                guard let img = DesignRenderer.render(page: p, size: size, scale: 1, transparent: transparent, loader: loader) else { return false }
                frames.append(img)
            }
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { return false }
            let fd: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
            CGImageDestinationSetProperties(dest, fd as CFDictionary)
            for img in frames {
                let ff: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.2]]
                CGImageDestinationAddImage(dest, img, ff as CFDictionary)
            }
            return CGImageDestinationFinalize(dest)
        case .svg:
            let str = svg(page: page, size: size, transparent: transparent, loader: loader)
            do { try str.write(to: url, atomically: true, encoding: .utf8); return true } catch { return false }
        }
    }

    static func svg(page: DesignPage, size: CGSize, transparent: Bool, loader: DesignRenderer.ImageLoader) -> String {
        var out = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(size.width))\" height=\"\(Int(size.height))\" viewBox=\"0 0 \(Int(size.width)) \(Int(size.height))\">\n"
        if !transparent {
            switch page.background {
            case .solid(let c):
                out += "<rect width=\"100%\" height=\"100%\" fill=\"\(c.hex)\"/>\n"
            case .gradient(let c1, let c2, let angle):
                let rad = angle * .pi / 180
                let x1 = 0.5 - 0.5 * cos(rad), y1 = 0.5 - 0.5 * sin(rad)
                let x2 = 0.5 + 0.5 * cos(rad), y2 = 0.5 + 0.5 * sin(rad)
                out += "<defs><linearGradient id=\"bg\" x1=\"\(x1)\" y1=\"\(y1)\" x2=\"\(x2)\" y2=\"\(y2)\"><stop offset=\"0%\" stop-color=\"\(c1.hex)\"/><stop offset=\"100%\" stop-color=\"\(c2.hex)\"/></linearGradient></defs>\n"
                out += "<rect width=\"100%\" height=\"100%\" fill=\"url(#bg)\"/>\n"
            case .none: break
            }
        }
        for el in page.elements {
            let native = (el.kind == .rectangle || el.kind == .ellipse) && (el.fill == .none || { if case .solid = el.fill { return true }; return false }()) && !el.shadow
            if native {
                let f: String = { if case .solid(let c) = el.fill { return c.hex }; return "none" }()
                let st = el.strokeWidth > 0 ? " stroke=\"\(el.stroke.hex)\" stroke-width=\"\(el.strokeWidth)\"" : ""
                let op = el.opacity < 1 ? " opacity=\"\(el.opacity)\"" : ""
                let tr = el.rotation != 0 ? " transform=\"rotate(\(el.rotation) \(el.frame.midX) \(el.frame.midY))\"" : ""
                if el.kind == .rectangle {
                    out += "<rect x=\"\(el.frame.minX)\" y=\"\(el.frame.minY)\" width=\"\(el.frame.width)\" height=\"\(el.frame.height)\" rx=\"\(el.cornerRadius)\" fill=\"\(f)\"\(st)\(op)\(tr)/>\n"
                } else {
                    out += "<ellipse cx=\"\(el.frame.midX)\" cy=\"\(el.frame.midY)\" rx=\"\(el.frame.width / 2)\" ry=\"\(el.frame.height / 2)\" fill=\"\(f)\"\(st)\(op)\(tr)/>\n"
                }
            } else {
                let pg = DesignPage(background: .none, elements: [el])
                if let img = DesignRenderer.render(page: pg, size: size, scale: 1, transparent: true, loader: loader) {
                    let b64 = pngBase64(img)
                    out += "<image href=\"data:image/png;base64,\(b64)\" x=\"0\" y=\"0\" width=\"\(Int(size.width))\" height=\"\(Int(size.height))\"/>\n"
                }
            }
        }
        out += "</svg>"
        return out
    }

    private static func pngBase64(_ img: CGImage) -> String {
        let d = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil) else { return "" }
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
        return Data(d as Data).base64EncodedString()
    }
}

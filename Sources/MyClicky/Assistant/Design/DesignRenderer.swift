import AppKit
import CoreGraphics

enum DesignRenderer {
    typealias ImageLoader = (String) -> CGImage?

    static func render(page: DesignPage, size: CGSize, scale: Double = 1, transparent: Bool = false, loader: ImageLoader = { _ in nil }) -> CGImage? {
        let pixelWidth = max(Int((size.width * scale).rounded()), 1)
        let pixelHeight = max(Int((size.height * scale).rounded()), 1)
        guard let ctx = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(-scale))
        draw(page: page, size: size, in: ctx, transparent: transparent, loader: loader)
        return ctx.makeImage()
    }

    static func draw(page: DesignPage, size: CGSize, in ctx: CGContext, transparent: Bool, loader: ImageLoader) {
        let pageRect = CGRect(origin: .zero, size: size)
        if !transparent {
            fill(page.background, path: CGPath(rect: pageRect, transform: nil), bounds: pageRect, in: ctx)
        }
        for element in page.elements {
            draw(element, in: ctx, loader: loader)
        }
    }

    static func fill(_ fill: DesignFill, path: CGPath, bounds: CGRect, in ctx: CGContext) {
        switch fill {
        case .none:
            break
        case .solid(let color):
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.setFillColor(color.cgColor)
            ctx.fill(bounds)
            ctx.restoreGState()
        case .gradient(let c1, let c2, let angle):
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let length = max(bounds.width, bounds.height)
            let half = length / 2
            let rad = angle * .pi / 180
            let dx = cos(rad) * half
            let dy = sin(rad) * half
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                colors: [c1.cgColor, c2.cgColor] as CFArray,
                locations: [0, 1]
            )!
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: center.x - dx, y: center.y - dy),
                end: CGPoint(x: center.x + dx, y: center.y + dy),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }
    }

    static func draw(_ e: DesignElement, in ctx: CGContext, loader: ImageLoader) {
        ctx.saveGState()
        ctx.setAlpha(e.opacity)

        if e.shadow {
            ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)

        let frame = e.frame
        let center = CGPoint(x: frame.midX, y: frame.midY)
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: e.rotation * .pi / 180)
        ctx.scaleBy(x: e.flipH ? -1 : 1, y: e.flipV ? -1 : 1)
        ctx.translateBy(x: -center.x, y: -center.y)

        switch e.kind {
        case .rectangle, .ellipse, .triangle, .star, .hexagon:
            let path = shapePath(e.kind, in: frame, cornerRadius: e.cornerRadius)
            fill(e.fill, path: path, bounds: frame, in: ctx)
            if e.strokeWidth > 0 {
                ctx.addPath(path)
                ctx.setStrokeColor(e.stroke.cgColor)
                ctx.setLineWidth(e.strokeWidth)
                ctx.strokePath()
            }
        case .line:
            let lineWidth = max(e.strokeWidth, 1)
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(e.stroke.cgColor)
            ctx.move(to: CGPoint(x: frame.minX, y: frame.midY))
            ctx.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
            ctx.strokePath()
        case .arrow:
            let lineWidth = max(e.strokeWidth, 1)
            let headLength = max(lineWidth * 3, 12)
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            ctx.setStrokeColor(e.stroke.cgColor)
            ctx.move(to: CGPoint(x: frame.minX, y: frame.midY))
            ctx.addLine(to: CGPoint(x: frame.maxX - headLength, y: frame.midY))
            ctx.strokePath()
            let headPath = CGMutablePath()
            headPath.move(to: CGPoint(x: frame.maxX, y: frame.midY))
            headPath.addLine(to: CGPoint(x: frame.maxX - headLength, y: frame.midY - lineWidth * 2))
            headPath.addLine(to: CGPoint(x: frame.maxX - headLength, y: frame.midY + lineWidth * 2))
            headPath.closeSubpath()
            ctx.addPath(headPath)
            ctx.setFillColor(e.stroke.cgColor)
            ctx.fillPath()
        case .drawing:
            guard e.points.count >= 2 else { break }
            let lineWidth = max(e.strokeWidth, 1)
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(e.stroke.cgColor)
            let first = e.points[0]
            ctx.move(to: CGPoint(x: frame.minX + first.x * frame.width, y: frame.minY + first.y * frame.height))
            for p in e.points.dropFirst() {
                ctx.addLine(to: CGPoint(x: frame.minX + p.x * frame.width, y: frame.minY + p.y * frame.height))
            }
            ctx.strokePath()
        case .text:
            drawText(e, in: ctx)
        case .image:
            drawImage(e, in: ctx, loader: loader)
        case .qr:
            drawQR(e, in: ctx)
        case .chart:
            drawChart(e, in: ctx)
        case .table:
            drawTable(e, in: ctx)
        case .icon:
            drawIcon(e, in: ctx)
        }

        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    static func shapePath(_ kind: DesignElementKind, in rect: CGRect, cornerRadius: Double) -> CGPath {
        switch kind {
        case .rectangle:
            if cornerRadius > 0 {
                let maxR = min(rect.width, rect.height) / 2
                let r = min(cornerRadius, maxR)
                return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
            }
            return CGPath(rect: rect, transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: rect, transform: nil)
        case .triangle:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
            return path
        case .star:
            let path = CGMutablePath()
            let cx = rect.midX
            let cy = rect.midY
            let outerR = min(rect.width, rect.height) / 2
            let innerR = outerR * 0.45
            for i in 0..<10 {
                let r = i % 2 == 0 ? outerR : innerR
                let angle = -Double.pi / 2 + Double(i) * .pi / 5
                let pt = CGPoint(x: cx + CGFloat(cos(angle) * r), y: cy + CGFloat(sin(angle) * r))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            return path
        case .hexagon:
            let path = CGMutablePath()
            let cx = rect.midX
            let cy = rect.midY
            let rx = rect.width / 2
            let ry = rect.height / 2
            for i in 0..<6 {
                let angle = Double(i) * .pi / 3
                let pt = CGPoint(x: cx + CGFloat(cos(angle) * rx), y: cy + CGFloat(sin(angle) * ry))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            return path
        default:
            return CGPath(rect: rect, transform: nil)
        }
    }
}

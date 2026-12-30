import AppKit
import CoreGraphics

extension DesignRenderer {

    static func drawImage(_ e: DesignElement, in ctx: CGContext, loader: ImageLoader) {
        let frame = e.frame
        let file = e.image.file
        guard !file.isEmpty else {
            ctx.setFillColor(gray: 0.88, alpha: 1)
            ctx.fill(frame)
            let sunR = min(frame.width, frame.height) * 0.08
            ctx.setFillColor(gray: 0.55, alpha: 1)
            ctx.fillEllipse(in: CGRect(
                x: frame.maxX - frame.width * 0.25 - sunR,
                y: frame.minY + frame.height * 0.15,
                width: sunR * 2, height: sunR * 2))
            ctx.setFillColor(gray: 0.6, alpha: 1)
            ctx.move(to: CGPoint(x: frame.minX + frame.width * 0.1, y: frame.maxY))
            ctx.addLine(to: CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.35))
            ctx.addLine(to: CGPoint(x: frame.minX + frame.width * 0.9, y: frame.maxY))
            ctx.closePath()
            ctx.fillPath()
            return
        }
        guard let cgImage = loader(file) else { return }
        let processed = DesignImageProcessing.process(cgImage, style: e.image, cacheKey: file)
        let screen = drawMockup(e.image.mockup, in: frame, ctx: ctx)
        ctx.saveGState()
        ctx.addPath(cropPath(e, rect: screen))
        ctx.clip()
        let fill = max(screen.width / CGFloat(processed.width), screen.height / CGFloat(processed.height))
        let size = CGSize(width: CGFloat(processed.width) * fill, height: CGFloat(processed.height) * fill)
        drawUpright(processed, in: CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2,
                                          width: size.width, height: size.height), ctx: ctx)
        ctx.restoreGState()
        if e.strokeWidth > 0 {
            ctx.setStrokeColor(e.stroke.cgColor)
            ctx.setLineWidth(e.strokeWidth)
            ctx.addPath(cropPath(e, rect: screen))
            ctx.strokePath()
        }
    }

    static func drawUpright(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    static func cropPath(_ e: DesignElement, rect: CGRect) -> CGPath {
        switch e.image.crop {
        case .none:
            if e.cornerRadius > 0 {
                return CGPath(roundedRect: rect, cornerWidth: e.cornerRadius, cornerHeight: e.cornerRadius, transform: nil)
            }
            return CGPath(rect: rect, transform: nil)
        case .circle:
            return CGPath(ellipseIn: rect, transform: nil)
        case .rounded:
            let r = e.cornerRadius > 0 ? e.cornerRadius : min(rect.width, rect.height) * 0.12
            return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        case .star:
            return shapePath(.star, in: rect, cornerRadius: 0)
        case .hexagon:
            return shapePath(.hexagon, in: rect, cornerRadius: 0)
        }
    }

    static func drawMockup(_ mockup: DesignMockup, in frame: CGRect, ctx: CGContext) -> CGRect {
        switch mockup {
        case .none:
            return frame
        case .phone:
            let radius = frame.width * 0.12
            ctx.setFillColor(gray: 0.1, alpha: 1)
            ctx.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
            let inset = frame.width * 0.04
            let screen = frame.insetBy(dx: inset, dy: inset)
            let pillW = screen.width * 0.3
            let pillH: CGFloat = 6
            let pillRect = CGRect(
                x: screen.midX - pillW / 2,
                y: screen.minY + 4,
                width: pillW, height: pillH)
            ctx.setFillColor(gray: 0.1, alpha: 1)
            ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil))
            ctx.fillPath()
            return screen
        case .laptop:
            let bezelH = frame.height * 0.92
            let bezelRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: bezelH)
            let radius = frame.width * 0.03
            ctx.setFillColor(gray: 0.1, alpha: 1)
            ctx.addPath(CGPath(roundedRect: bezelRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
            let baseRect = CGRect(x: frame.minX, y: frame.minY + bezelH, width: frame.width, height: frame.height * 0.08)
            ctx.setFillColor(gray: 0.7, alpha: 1)
            ctx.fill(baseRect)
            let inset = frame.width * 0.03
            return bezelRect.insetBy(dx: inset, dy: inset)
        case .browser:
            let radius: CGFloat = 8
            ctx.setFillColor(.white)
            ctx.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.fillPath()
            let titleH = max(24, frame.height * 0.08)
            let titleRect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: titleH)
            ctx.setFillColor(gray: 0.92, alpha: 1)
            ctx.fill(titleRect)
            let dotR: CGFloat = 5
            let dotY = titleRect.midY - dotR
            let colors: [CGColor] = [
                NSColor.systemRed.cgColor,
                NSColor.systemYellow.cgColor,
                NSColor.systemGreen.cgColor
            ]
            for (i, color) in colors.enumerated() {
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(
                    x: titleRect.minX + 12 + CGFloat(i) * (dotR * 2 + 6),
                    y: dotY, width: dotR * 2, height: dotR * 2))
            }
            return CGRect(x: frame.minX, y: titleRect.maxY, width: frame.width, height: frame.height - titleH)
        }
    }
}

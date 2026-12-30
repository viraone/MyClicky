import AppKit
import CoreText

extension DesignRenderer {

    static func font(_ t: DesignTextStyle) -> NSFont {
        var f = NSFont(name: t.fontName, size: t.size)
            ?? NSFontManager.shared.font(withFamily: t.fontName, traits: [], weight: 5, size: t.size)
            ?? NSFont.systemFont(ofSize: t.size)
        if t.bold { f = NSFontManager.shared.convert(f, toHaveTrait: .boldFontMask) }
        if t.italic { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
        return f
    }

    static func displayString(_ t: DesignTextStyle) -> String {
        switch t.list {
        case .none:
            return t.string
        case .bullet:
            return t.string.components(separatedBy: "\n")
                .map { "• \($0)" }.joined(separator: "\n")
        case .numbered:
            let lines = t.string.components(separatedBy: "\n")
            return lines.enumerated()
                .map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        }
    }

    static func textAttributes(_ t: DesignTextStyle, outline: Bool) -> [NSAttributedString.Key: Any] {
        let para = NSMutableParagraphStyle()
        switch t.alignment {
        case .left: para.alignment = .left
        case .center: para.alignment = .center
        case .right: para.alignment = .right
        }
        para.lineHeightMultiple = t.lineSpacing
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font(t),
            .kern: t.letterSpacing,
            .paragraphStyle: para,
            .foregroundColor: NSColor(cgColor: t.color.cgColor) ?? .black,
        ]
        if outline {
            attrs[.strokeColor] = NSColor(cgColor: t.outlineColor.cgColor)
            attrs[.strokeWidth] = t.outlineWidth * 2 / t.size * 100
        }
        return attrs
    }

    static func drawText(_ e: DesignElement, in ctx: CGContext) {
        let t = e.text
        let str = displayString(t)
        guard !str.isEmpty else { return }
        ctx.saveGState()
        ctx.translateBy(x: e.x, y: e.y + e.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        if t.outlineWidth > 0 {
            drawPass(t, str, e, ctx, outline: true)
        }
        drawPass(t, str, e, ctx, outline: false)
        ctx.restoreGState()
    }

    private static func drawPass(
        _ t: DesignTextStyle, _ str: String,
        _ e: DesignElement, _ ctx: CGContext, outline: Bool
    ) {
        let attrs = textAttributes(t, outline: outline)
        if t.curve == 0 {
            let aStr = NSAttributedString(string: str, attributes: attrs)
            let framesetter = CTFramesetterCreateWithAttributedString(aStr)
            let sz = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter, CFRange(location: 0, length: 0),
                nil, CGSize(width: e.width, height: .greatestFiniteMagnitude), nil)
            let needed = ceil(sz.height)
            let path = CGPath(rect: CGRect(
                x: 0, y: (e.height - needed) / 2,
                width: e.width, height: needed + 2), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter,
                CFRange(location: 0, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
        } else {
            let theta = t.curve * .pi / 180
            let chars = Array(str.replacingOccurrences(of: "\n", with: " "))
            let f = font(t)
            let widths = chars.map { c -> CGFloat in
                let line = CTLineCreateWithAttributedString(
                    NSAttributedString(string: String(c), attributes: [.font: f]))
                return CTLineGetTypographicBounds(line, nil, nil, nil)
            }
            let L = widths.reduce(0, +) + CGFloat(chars.count) * t.letterSpacing
            let R = L / theta
            var s: CGFloat = 0
            for (i, c) in chars.enumerated() {
                let phi = ((s + widths[i] / 2) / L - 0.5) * theta
                let px = e.width / 2 + R * sin(phi)
                let py = e.height / 2 - R * (1 - cos(phi))
                let line = CTLineCreateWithAttributedString(
                    NSAttributedString(string: String(c), attributes: attrs))
                let w = widths[i]
                ctx.saveGState()
                ctx.translateBy(x: px, y: py)
                ctx.rotate(by: -phi)
                ctx.textPosition = CGPoint(x: -w / 2, y: 0)
                CTLineDraw(line, ctx)
                ctx.restoreGState()
                s += w + t.letterSpacing
            }
        }
    }
}

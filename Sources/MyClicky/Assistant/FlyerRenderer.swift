import AppKit
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1080x1350 poster (ported from the reference build.py) into a
/// CGImage. The live preview and the saved PNG both come from `render`.
enum FlyerRenderer {
    static let canvasWidth: CGFloat = 1080
    static let canvasHeight: CGFloat = 1350

    static let paper = CGColor(srgbRed: 243.0 / 255, green: 233.0 / 255, blue: 212.0 / 255, alpha: 1)
    static let ink = CGColor(srgbRed: 25.0 / 255, green: 21.0 / 255, blue: 19.0 / 255, alpha: 1)
    static let red = CGColor(srgbRed: 213.0 / 255, green: 69.0 / 255, blue: 43.0 / 255, alpha: 1)
    static let gold = CGColor(srgbRed: 240.0 / 255, green: 174.0 / 255, blue: 44.0 / 255, alpha: 1)

    /// The four card colours, in order and repeating.
    static let cardColors: [CGColor] = [
        CGColor(srgbRed: 240.0 / 255, green: 174.0 / 255, blue: 44.0 / 255, alpha: 1),
        CGColor(srgbRed: 30.0 / 255, green: 106.0 / 255, blue: 104.0 / 255, alpha: 1),
        CGColor(srgbRed: 213.0 / 255, green: 69.0 / 255, blue: 43.0 / 255, alpha: 1),
        CGColor(srgbRed: 60.0 / 255, green: 74.0 / 255, blue: 134.0 / 255, alpha: 1),
    ]

    // MARK: - Entry points

    /// Renders the whole flyer. `scale` below 1 is for the faster preview;
    /// `scale` 1 is the 1080x1350 PNG.
    static func render(show: FlyerShow, comics: [FlyerComic], images: [UUID: CGImage], scale: CGFloat = 1) -> CGImage? {
        let width = Int((canvasWidth * scale).rounded())
        let height = Int((canvasHeight * scale).rounded())
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        ctx.scaleBy(x: CGFloat(width) / canvasWidth, y: CGFloat(height) / canvasHeight)
        ctx.interpolationQuality = .high
        ctx.setShouldAntialias(true)

        drawBackground(ctx)
        let layout = FlyerLayout(count: comics.count)
        drawHeader(ctx, show: show, layout: layout)
        drawCards(ctx, comics: comics, images: images, layout: layout)
        drawFooter(ctx, show: show, layout: layout)
        return ctx.makeImage()
    }

    /// PNG bytes for the 1080x1350 export.
    static func pngData(for image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    @discardableResult
    static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }

    // MARK: - Coordinates

    /// A rect with y measured down from the top of the canvas, converted to
    /// CGContext's y-up space.
    private static func flipped(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: canvasHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func top(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        flipped(CGRect(x: x, y: y, width: width, height: height))
    }

    // MARK: - Fonts and text

    private static func poster(_ size: CGFloat) -> NSFont {
        NSFont(name: "Futura-CondensedExtraBold", size: size) ?? .systemFont(ofSize: size, weight: .heavy)
    }

    private static func detail(_ size: CGFloat) -> NSFont {
        NSFont(name: "DINCondensed-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
    }

    private static func makeLine(_ text: String, font: NSFont, color: CGColor, tracking: CGFloat = 0) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .kern: tracking,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    private static func lineWidth(_ line: CTLine) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Draws at `x` (the pen start) on the given top-down baseline. With a
    /// `squeezeTo` width the glyphs and spacing are stretched/squeezed
    /// horizontally to exactly that width — SVG's textLength.
    private static func draw(_ ctx: CGContext, line: CTLine, x: CGFloat, baseline: CGFloat, squeezeTo: CGFloat? = nil) {
        let natural = lineWidth(line)
        var factor: CGFloat = 1
        if let squeezeTo, natural > 0 { factor = squeezeTo / natural }
        ctx.saveGState()
        if factor != 1 {
            // CTLineDraw resets the text matrix, so stretch through the CTM:
            // move the pen to (x, baseline) and scale the glyphs only in x.
            ctx.translateBy(x: x, y: canvasHeight - baseline)
            ctx.scaleBy(x: factor, y: 1)
            ctx.textPosition = .zero
        } else {
            ctx.textPosition = CGPoint(x: x, y: canvasHeight - baseline)
        }
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func drawSqueezed(_ ctx: CGContext, text: String, font: NSFont, color: CGColor,
                                     x: CGFloat, baseline: CGFloat, width: CGFloat) {
        guard !text.isEmpty else { return }
        draw(ctx, line: makeLine(text, font: font, color: color), x: x, baseline: baseline, squeezeTo: width)
    }

    private static func drawCentered(_ ctx: CGContext, text: String, font: NSFont, color: CGColor,
                                     centerX: CGFloat, baseline: CGFloat, tracking: CGFloat = 0) {
        guard !text.isEmpty else { return }
        let line = makeLine(text, font: font, color: color, tracking: tracking)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        draw(ctx, line: line, x: centerX - bounds.midX, baseline: baseline)
    }

    private static func drawLeft(_ ctx: CGContext, text: String, font: NSFont, color: CGColor,
                                 x: CGFloat, baseline: CGFloat, tracking: CGFloat = 0) {
        guard !text.isEmpty else { return }
        draw(ctx, line: makeLine(text, font: font, color: color, tracking: tracking), x: x, baseline: baseline)
    }

    /// The first baseline of a CSS line box: top + half-leading + ascent.
    private static func firstBaseline(font: NSFont, top: CGFloat, lineHeight: CGFloat) -> CGFloat {
        top + (lineHeight - (font.ascender - font.descender)) / 2 + font.ascender
    }

    // MARK: - Background, header

    private static func drawBackground(_ ctx: CGContext) {
        ctx.setFillColor(paper)
        ctx.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
    }

    private static func drawHeader(_ ctx: CGContext, show: FlyerShow, layout: FlyerLayout) {
        ctx.setFillColor(ink)
        ctx.fill(top(54, 47, 180, 6))
        ctx.fill(top(846, 47, 180, 6))

        drawCentered(ctx, text: show.topLine, font: detail(40), color: ink, centerX: 540, baseline: 63, tracking: 7)

        ctx.saveGState()
        if layout.rows > 1 {
            // translate(540 84) scale(.92 .72) translate(-540 -84), in CG's y-up space.
            ctx.translateBy(x: 540, y: canvasHeight - 84)
            ctx.scaleBy(x: 0.92, y: 0.72)
            ctx.translateBy(x: -540, y: -(canvasHeight - 84))
        }
        drawSqueezed(ctx, text: show.titleLine1, font: poster(184), color: ink, x: 54, baseline: 232, width: 972)
        drawSqueezed(ctx, text: show.titleLine2, font: poster(216), color: ink, x: 62, baseline: 424, width: 972)
        drawSqueezed(ctx, text: show.titleLine2, font: poster(216), color: red, x: 54, baseline: 416, width: 972)
        ctx.restoreGState()
    }

    // MARK: - Cards

    private static func drawCards(_ ctx: CGContext, comics: [FlyerComic], images: [UUID: CGImage], layout: FlyerLayout) {
        for (i, comic) in comics.enumerated() {
            guard i < layout.cardFrames.count else { break }
            let card = layout.cardFrames[i]

            // box-shadow: 10px 10px 0 #191513
            ctx.setFillColor(ink)
            ctx.fill(flipped(card.offsetBy(dx: 10, dy: 10)))

            ctx.setFillColor(cardColors[i % cardColors.count])
            ctx.fill(flipped(card))

            drawDots(ctx, card: card)
            drawBorder(ctx, card: card)

            if let info = comic.info, let image = images[comic.id] {
                let frame = layout.photoFrame(index: i, info: info, zoom: comic.zoom, lift: comic.lift)
                ctx.saveGState()
                ctx.clip(to: flipped(card.insetBy(dx: 6, dy: 6)))
                drawSticker(ctx, image: image, frame: frame)
                ctx.restoreGState()
            }

            let plate = layout.plateFrame(at: i)
            ctx.setFillColor(ink)
            ctx.fill(flipped(plate))
            ctx.saveGState()
            ctx.clip(to: flipped(plate))
            let name = comic.name.uppercased()
            if !name.isEmpty {
                let font = poster(layout.nameSize)
                let baseline = plate.minY
                    + (layout.plateHeight - (font.ascender - font.descender)) / 2
                    + font.ascender
                drawCentered(ctx, text: name, font: font, color: paper, centerX: plate.midX, baseline: baseline, tracking: 1)
            }
            ctx.restoreGState()
        }
    }

    /// The faint ink dot pattern: 2.4px dots every 14px, aligned to the
    /// card's padding box and clipped inside the border.
    private static func drawDots(_ ctx: CGContext, card: CGRect) {
        let inner = card.insetBy(dx: 6, dy: 6)
        guard inner.width > 0, inner.height > 0 else { return }
        ctx.saveGState()
        ctx.clip(to: flipped(inner))
        ctx.setFillColor(ink.copy(alpha: 0.20)!)
        let step: CGFloat = 14
        let radius: CGFloat = 2.4
        var y = inner.minY + 7
        while y < inner.maxY {
            var x = inner.minX + 7
            while x < inner.maxX {
                ctx.fillEllipse(in: CGRect(x: x - radius, y: canvasHeight - y - radius,
                                           width: radius * 2, height: radius * 2))
                x += step
            }
            y += step
        }
        ctx.restoreGState()
    }

    private static func drawBorder(_ ctx: CGContext, card: CGRect) {
        ctx.setFillColor(ink)
        ctx.fill(flipped(CGRect(x: card.minX, y: card.minY, width: card.width, height: 6)))
        ctx.fill(flipped(CGRect(x: card.minX, y: card.maxY - 6, width: card.width, height: 6)))
        ctx.fill(flipped(CGRect(x: card.minX, y: card.minY, width: 6, height: card.height)))
        ctx.fill(flipped(CGRect(x: card.maxX - 6, y: card.minY, width: 6, height: card.height)))
    }

    /// The cutout with its 5px paper sticker outline (the chained CSS
    /// drop-shadows union nine shifted silhouettes) and a 9,9 ink shadow at 35%.
    private static func drawSticker(_ ctx: CGContext, image: CGImage, frame: CGRect) {
        let r = flipped(frame)
        let offsets: [(CGFloat, CGFloat)] = [
            (-5, -5), (0, -5), (5, -5),
            (-5, 0), (0, 0), (5, 0),
            (-5, 5), (0, 5), (5, 5),
        ]

        // Shadow first (beneath), composited as one 35% layer so overlapping
        // silhouettes don't get darker than each other.
        ctx.saveGState()
        ctx.setAlpha(0.35)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setFillColor(ink)
        for (dx, dy) in offsets {
            fillSilhouette(ctx, image: image, rect: r, dx: dx + 9, dy: dy + 9)
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        // Paper outline, then the photo itself.
        ctx.setFillColor(paper)
        for (dx, dy) in offsets {
            fillSilhouette(ctx, image: image, rect: r, dx: dx, dy: dy)
        }
        ctx.draw(image, in: r)
    }

    /// Fills the alpha silhouette of `image` at the rect, shifted by dx/dy
    /// where dy is positive downward.
    private static func fillSilhouette(_ ctx: CGContext, image: CGImage, rect: CGRect, dx: CGFloat, dy: CGFloat) {
        let shifted = rect.offsetBy(dx: dx, dy: -dy)
        ctx.saveGState()
        ctx.clip(to: shifted, mask: image)
        ctx.fill(shifted)
        ctx.restoreGState()
    }

    // MARK: - Footer

    private static func drawFooter(_ ctx: CGContext, show: FlyerShow, layout: FlyerLayout) {
        let footerTop = layout.footerTop
        ctx.setFillColor(ink)
        ctx.fill(top(0, footerTop, canvasWidth, canvasHeight - footerTop))

        ctx.saveGState()
        if layout.rows > 1 {
            // transform: scale(.83); transform-origin: 540px 0 (the footer's top).
            ctx.translateBy(x: 540, y: canvasHeight - footerTop)
            ctx.scaleBy(x: 0.83, y: 0.83)
            ctx.translateBy(x: -540, y: -(canvasHeight - footerTop))
        }

        // Date column: x 54, width 330, centred, top 36.
        let columnCenter: CGFloat = 54 + 330 / 2
        var y = footerTop + 36

        let weekdayFont = detail(52)
        drawCentered(ctx, text: FlyerDateText.weekday(show.date), font: weekdayFont, color: paper,
                     centerX: columnCenter,
                     baseline: firstBaseline(font: weekdayFont, top: y, lineHeight: 52),
                     tracking: 14)
        y += 52

        let dateFont = poster(112)
        drawCentered(ctx, text: FlyerDateText.monthDay(show.date), font: dateFont, color: gold,
                     centerX: columnCenter,
                     baseline: firstBaseline(font: dateFont, top: y, lineHeight: 112 * 1.08))
        y += 112 * 1.08

        let yearFont = detail(44)
        drawCentered(ctx, text: FlyerDateText.year(show.date), font: yearFont, color: paper,
                     centerX: columnCenter,
                     baseline: firstBaseline(font: yearFont, top: y, lineHeight: 44),
                     tracking: 20)

        // Red divider at x 420 from the footer top, y 38, 5x192.
        ctx.setFillColor(red)
        ctx.fill(top(420, footerTop + 38, 5, 192))

        // Right column: x 462, y 24 below the footer top.
        let rightX: CGFloat = 462
        var topY = footerTop + 24

        let showFont = poster(62)
        drawLeft(ctx, text: "SHOW " + show.showTime, font: showFont, color: paper,
                 x: rightX,
                 baseline: firstBaseline(font: showFont, top: topY, lineHeight: 62 * 1.05))
        topY += 62 * 1.05

        let doorsFont = detail(40)
        drawLeft(ctx, text: "DOORS OPEN AT " + show.doorsTime, font: doorsFont, color: gold,
                 x: rightX,
                 baseline: firstBaseline(font: doorsFont, top: topY, lineHeight: 40 * 1.2),
                 tracking: 4)
        topY += 40 * 1.2

        topY += 10
        let venueFont = poster(54)
        drawLeft(ctx, text: show.venue, font: venueFont, color: paper,
                 x: rightX,
                 baseline: firstBaseline(font: venueFont, top: topY, lineHeight: 54 * 1.15))
        topY += 54 * 1.15

        let cityFont = detail(32)
        drawLeft(ctx, text: show.city, font: cityFont, color: paper,
                 x: rightX,
                 baseline: firstBaseline(font: cityFont, top: topY, lineHeight: 32 * 1.1),
                 tracking: 13)

        ctx.restoreGState()
    }
}

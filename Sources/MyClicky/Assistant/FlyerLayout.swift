import CoreGraphics
import Foundation

/// One comic's cutout measurements in pixels, with the face box recorded
/// y-down from the top of the cutout. Field names match cutout.swift's JSON.
struct FlyerCutoutInfo: Codable, Equatable {
    var w: Double
    var h: Double
    var fx: Double
    var fy: Double
    var fw: Double

    /// The box cutout.swift uses when Vision finds a person but no face:
    /// Vision-normalised (bottom-left origin) x 0.3, y 0.55, width 0.4, height 0.3.
    /// Converted to a centre and a top-down y that is fx 0.5w, fy 0.3h, fw 0.4w.
    static func faceFallback(w: Double, h: Double) -> FlyerCutoutInfo {
        FlyerCutoutInfo(w: w, h: h, fx: w * 0.5, fy: h * 0.3, fw: w * 0.4)
    }
}

/// Geometry for the 1080x1350 flyer, ported from build.py (the HTML poster).
struct FlyerLayout: Equatable {
    static let width: CGFloat = 1080
    static let height: CGFloat = 1350
    static let margin: CGFloat = 54
    static let gap: CGFloat = 26

    let count: Int
    let cols: Int
    let rows: Int
    let gridTop: CGFloat
    let gridHeight: CGFloat
    let footerTop: CGFloat
    let plateHeight: CGFloat
    let nameSize: CGFloat
    let cardWidth: CGFloat
    let cardHeight: CGFloat

    init(count: Int) {
        let n = max(0, count)
        self.count = n

        let c: Int
        if n == 0 {
            c = 0
        } else if n <= 3 {
            c = n
        } else if n == 4 {
            c = 2
        } else {
            c = Int(ceil(Double(n) / 2.0))
        }
        self.cols = c

        let r: Int
        if c == 0 {
            r = 1
        } else {
            r = Int(ceil(Double(n) / Double(c)))
        }
        self.rows = r

        let gt: CGFloat
        let gh: CGFloat
        let ft: CGFloat
        let ph: CGFloat
        if r == 1 {
            gt = 458
            gh = 588
            ft = 1082
            ph = 78
        } else {
            gt = 362
            gh = 738
            ft = 1126
            ph = 56
        }
        self.gridTop = gt
        self.gridHeight = gh
        self.footerTop = ft
        self.plateHeight = ph

        let cw: CGFloat
        let ch: CGFloat
        let ns: CGFloat
        if c == 0 {
            cw = 0
            ch = 0
            ns = 54
        } else {
            cw = (FlyerLayout.width - 2 * FlyerLayout.margin - FlyerLayout.gap * CGFloat(c - 1)) / CGFloat(c)
            ch = (gh - FlyerLayout.gap * CGFloat(r - 1)) / CGFloat(r)
            let baseNameSize: CGFloat = r == 1 ? 54 : 36
            ns = min(baseNameSize, cw / 7.4)
        }
        self.cardWidth = cw
        self.cardHeight = ch
        self.nameSize = ns
    }

    var isSingleRow: Bool { rows <= 1 }
    var titleScaleX: CGFloat { isSingleRow ? 1 : 0.92 }
    var titleScaleY: CGFloat { isSingleRow ? 1 : 0.72 }
    var footerScale: CGFloat { isSingleRow ? 1 : 0.83 }

    var cardFrames: [CGRect] {
        if cols == 0 {
            return []
        }
        var frames: [CGRect] = []
        for i in 0..<count {
            let x = FlyerLayout.margin + CGFloat(i % cols) * (cardWidth + FlyerLayout.gap)
            let y = gridTop + CGFloat(i / cols) * (cardHeight + FlyerLayout.gap)
            frames.append(CGRect(x: x, y: y, width: cardWidth, height: cardHeight))
        }
        return frames
    }

    func photoFrame(index: Int, info: FlyerCutoutInfo, zoom: Double, lift: Double) -> CGRect {
        guard 0 <= index && index < count && cols > 0 else {
            return .zero
        }
        let z = CGFloat(zoom)
        let faceScale = min(cardWidth * 0.40, cardHeight * (rows == 1 ? 0.34 : 0.41))
        var scale = faceScale * z / CGFloat(info.fw)
        if rows == 1 {
            scale = max(scale, cardWidth / CGFloat(info.w))
        }
        let pw = CGFloat(info.w) * scale
        let ph = CGFloat(info.h) * scale
        var x = cardWidth / 2 - CGFloat(info.fx) * scale
        if pw >= cardWidth {
            x = min(0, max(cardWidth - pw, x))
        }
        var y = cardHeight * (rows == 1 ? 0.33 : 0.47) - CGFloat(info.fy) * scale
        y -= CGFloat(lift)
        y = max(y, cardHeight - plateHeight - ph + 4)
        let card = cardFrames[index]
        return CGRect(x: card.minX + 6 + x, y: card.minY + 6 + y, width: pw, height: ph)
    }

    func plateFrame(at index: Int) -> CGRect {
        guard 0 <= index && index < count && cols > 0 else {
            return .zero
        }
        let card = cardFrames[index]
        return CGRect(x: card.minX, y: card.maxY - plateHeight, width: cardWidth, height: plateHeight)
    }
}

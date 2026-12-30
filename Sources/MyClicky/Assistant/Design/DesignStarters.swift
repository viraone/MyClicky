import Foundation
import CoreGraphics

enum DesignStarter: String, CaseIterable, Identifiable {
    case announcement, showFlyer, story, quote, sale, slide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .announcement: return "Announcement"
        case .showFlyer: return "Show flyer"
        case .story: return "Story"
        case .quote: return "Quote"
        case .sale: return "Sale"
        case .slide: return "Slide"
        }
    }

    func document() -> DesignDocument {
        var doc = DesignDocument()
        doc.name = title
        switch self {
        case .announcement:
            doc.width = 1080
            doc.height = 1080
            let p = DesignPage(background: .gradient(DesignColor(hex: "#1B1F3B"), DesignColor(hex: "#3A2E6E"), angle: 90), elements: [
                box(kind: .rectangle, x: 90, y: 760, w: 900, h: 12, hex: "#FFD43B"),
                text("BIG NEWS", x: 90, y: 300, w: 900, h: 200, size: 150, colorHex: "#FFFFFF", bold: true),
                text("Tell everyone what is happening", x: 90, y: 520, w: 900, h: 120, size: 48, colorHex: "#E9ECEF", bold: false),
                text("Friday, 7 PM", x: 90, y: 820, w: 900, h: 90, size: 56, colorHex: "#FFD43B", bold: true)
            ])
            doc.pages = [p]
        case .showFlyer:
            doc.width = 1275
            doc.height = 1650
            let p = DesignPage(background: .solid(DesignColor(hex: "#F4EBD9")), elements: [
                text("COMEDY NIGHT", x: 60, y: 60, w: 1155, h: 190, size: 130, colorHex: "#C92A2A", bold: true),
                box(kind: .image, x: 100, y: 290, w: 520, h: 460, hex: "#DEE2E6"),
                box(kind: .image, x: 655, y: 290, w: 520, h: 460, hex: "#CED4DA"),
                box(kind: .image, x: 100, y: 790, w: 520, h: 460, hex: "#CED4DA"),
                box(kind: .image, x: 655, y: 790, w: 520, h: 460, hex: "#DEE2E6"),
                box(kind: .rectangle, x: 0, y: 1330, w: 1275, h: 320, hex: "#141414"),
                text("SHOW 7:00 PM · VENUE NAME", x: 60, y: 1420, w: 1155, h: 120, size: 56, colorHex: "#FFFFFF", bold: true)
            ])
            doc.pages = [p]
        case .story:
            doc.width = 1080
            doc.height = 1920
            let p = DesignPage(background: .gradient(DesignColor(hex: "#F76707"), DesignColor(hex: "#F03E3E"), angle: 90), elements: [
                box(kind: .star, x: 390, y: 260, w: 300, h: 300, hex: "#FFD43B"),
                text("NEW THIS WEEK", x: 80, y: 720, w: 920, h: 200, size: 100, colorHex: "#FFFFFF", bold: true),
                text("Swipe up for details", x: 80, y: 960, w: 920, h: 120, size: 52, colorHex: "#FFFFFF", bold: false),
                text("@yourname", x: 80, y: 1680, w: 920, h: 90, size: 44, colorHex: "#FFFFFF", bold: false)
            ])
            doc.pages = [p]
        case .quote:
            doc.width = 1080
            doc.height = 1080
            let p = DesignPage(background: .solid(DesignColor(hex: "#111111")), elements: [
                text("\u{201C}", x: 90, y: 130, w: 200, h: 220, size: 240, colorHex: "#FFD43B", bold: true),
                text("Write the line people will remember.", x: 90, y: 360, w: 900, h: 360, size: 72, colorHex: "#FFFFFF", bold: true),
                text("— Your name", x: 90, y: 800, w: 900, h: 90, size: 40, colorHex: "#ADB5BD", bold: false)
            ])
            doc.pages = [p]
        case .sale:
            doc.width = 1080
            doc.height = 1350
            let p = DesignPage(background: .solid(DesignColor(hex: "#FFF3BF")), elements: [
                box(kind: .ellipse, x: 190, y: 200, w: 700, h: 700, hex: "#E03131"),
                text("50% OFF", x: 190, y: 450, w: 700, h: 200, size: 140, colorHex: "#FFFFFF", bold: true),
                text("This weekend only", x: 90, y: 1020, w: 900, h: 100, size: 60, colorHex: "#212529", bold: true),
                text("yourshop.com", x: 90, y: 1160, w: 900, h: 80, size: 40, colorHex: "#495057", bold: false)
            ])
            doc.pages = [p]
        case .slide:
            doc.width = 1920
            doc.height = 1080
            var bulletText = text("One clear point\nA second point\nA third point", x: 140, y: 380, w: 1640, h: 500, size: 60, colorHex: "#495057", bold: false)
            bulletText.text.list = .bullet
            bulletText.text.alignment = .left
            let p = DesignPage(background: .solid(DesignColor(hex: "#FFFFFF")), elements: [
                box(kind: .rectangle, x: 0, y: 0, w: 40, h: 1080, hex: "#4C6EF5"),
                text("Slide title", x: 140, y: 120, w: 1640, h: 180, size: 110, colorHex: "#212529", bold: true),
                bulletText
            ])
            doc.pages = [p]
        }
        return doc
    }
}

private func text(_ string: String, x: Double, y: Double, w: Double, h: Double, size: Double, colorHex: String, bold: Bool) -> DesignElement {
    var el = DesignElement(kind: .text)
    el.x = x
    el.y = y
    el.width = w
    el.height = h
    el.fill = .none
    el.text.string = string
    el.text.size = size
    el.text.bold = bold
    el.text.color = DesignColor(hex: colorHex)
    return el
}

private func box(kind: DesignElementKind, x: Double, y: Double, w: Double, h: Double, hex: String) -> DesignElement {
    var el = DesignElement(kind: kind)
    el.x = x
    el.y = y
    el.width = w
    el.height = h
    el.fill = DesignFill.solid(DesignColor(hex: hex))
    return el
}

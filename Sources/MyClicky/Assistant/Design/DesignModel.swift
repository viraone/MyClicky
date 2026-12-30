import Foundation
import CoreGraphics

struct DesignColor: Codable, Equatable, Hashable, Sendable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") {
            s.removeFirst()
        }
        guard s.count == 6, let value = Int(s, radix: 16) else {
            self.init(r: 0, g: 0, b: 0, a: 1)
            return
        }
        let red = Double((value >> 16) & 0xFF) / 255.0
        let green = Double((value >> 8) & 0xFF) / 255.0
        let blue = Double(value & 0xFF) / 255.0
        self.init(r: red, g: green, b: blue, a: 1)
    }

    var hex: String {
        func component(_ value: Double) -> Int {
            max(0, min(255, Int((value * 255).rounded())))
        }
        let r = component(self.r)
        let g = component(self.g)
        let b = component(self.b)
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    var cgColor: CGColor {
        CGColor(
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            components: [r, g, b, a]
        ) ?? CGColor(gray: 0, alpha: a)
    }

    static let black = DesignColor(r: 0, g: 0, b: 0, a: 1)
    static let white = DesignColor(r: 1, g: 1, b: 1, a: 1)
    static let clear = DesignColor(r: 0, g: 0, b: 0, a: 0)
}

enum DesignFill: Codable, Equatable, Sendable {
    case none
    case solid(DesignColor)
    case gradient(DesignColor, DesignColor, angle: Double)
}

enum DesignElementKind: String, Codable, CaseIterable, Equatable, Sendable {
    case text
    case image
    case rectangle
    case ellipse
    case triangle
    case star
    case hexagon
    case line
    case arrow
    case drawing
    case qr
    case chart
    case table
    case icon
}

enum DesignTextAlignment: String, Codable, CaseIterable, Equatable, Sendable {
    case left
    case center
    case right
}

enum DesignListStyle: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case bullet
    case numbered
}

enum DesignCropShape: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case circle
    case rounded
    case star
    case hexagon
}

enum DesignFilter: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case mono
    case sepia
    case vivid
    case fade
    case noir
}

enum DesignMockup: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case phone
    case laptop
    case browser
}

enum DesignChartType: String, Codable, CaseIterable, Equatable, Sendable {
    case bar
    case line
    case pie
}

enum DesignIcon: String, Codable, CaseIterable, Equatable, Sendable {
    case star
    case heart
    case check
    case cross
    case pin
    case mic
    case ticket
    case calendar
    case clock
    case play
    case bolt
    case music
}

struct DesignPoint: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
}

struct DesignTextStyle: Codable, Equatable, Sendable {
    var string = "Text"
    var fontName = "Helvetica Neue"
    var size: Double = 64
    var bold = false
    var italic = false
    var color = DesignColor.black
    var alignment = DesignTextAlignment.center
    var letterSpacing: Double = 0
    var lineSpacing: Double = 1
    var outlineColor = DesignColor.white
    var outlineWidth: Double = 0
    var curve: Double = 0
    var list = DesignListStyle.none
}

struct DesignImageStyle: Codable, Equatable, Sendable {
    var file = ""
    var crop = DesignCropShape.none
    var brightness: Double = 0
    var contrast: Double = 1
    var saturation: Double = 1
    var warmth: Double = 0
    var blur: Double = 0
    var filter = DesignFilter.none
    var removeBackground = false
    var mockup = DesignMockup.none
}

struct DesignChartData: Codable, Equatable, Sendable {
    var type = DesignChartType.bar
    var labels: [String] = ["A", "B", "C"]
    var values: [Double] = [3, 5, 2]
}

struct DesignTableData: Codable, Equatable, Sendable {
    var rows: [[String]] = [["Item", "Value"], ["One", "1"], ["Two", "2"]]
    var headerRow = true
}

struct DesignElement: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var kind: DesignElementKind
    var x: Double = 0
    var y: Double = 0
    var width: Double = 200
    var height: Double = 200
    var rotation: Double = 0
    var opacity: Double = 1
    var flipH = false
    var flipV = false
    var locked = false
    var groupID: UUID? = nil
    var fill = DesignFill.solid(DesignColor(hex: "#4C6EF5"))
    var stroke = DesignColor.black
    var strokeWidth: Double = 0
    var cornerRadius: Double = 0
    var shadow = false
    var text = DesignTextStyle()
    var image = DesignImageStyle()
    var chart = DesignChartData()
    var table = DesignTableData()
    var qrText = "https://example.com"
    var icon = DesignIcon.star
    var points: [DesignPoint] = []

    init(kind: DesignElementKind) {
        self.kind = kind
    }

    var frame: CGRect {
        get {
            CGRect(x: x, y: y, width: width, height: height)
        }
        set {
            x = newValue.origin.x
            y = newValue.origin.y
            width = newValue.size.width
            height = newValue.size.height
        }
    }
}

struct DesignPage: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var background = DesignFill.solid(.white)
    var elements: [DesignElement] = []
}

struct DesignDocument: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name = "Untitled design"
    var width: Double = 1080
    var height: Double = 1080
    var pages: [DesignPage] = [DesignPage()]

    var size: CGSize {
        CGSize(width: width, height: height)
    }

    static func blank(_ preset: DesignSizePreset, name: String = "Untitled design") -> DesignDocument {
        var document = DesignDocument()
        document.name = name
        document.width = preset.size.width
        document.height = preset.size.height
        document.pages = [DesignPage()]
        return document
    }
}

enum DesignSizePreset: String, Codable, CaseIterable, Equatable, Identifiable, Sendable {
    case instagramPost
    case instagramPortrait
    case story
    case flyer
    case poster
    case thumbnail
    case presentation

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .instagramPost:
            return "Instagram post"
        case .instagramPortrait:
            return "Instagram portrait"
        case .story:
            return "Story"
        case .flyer:
            return "Flyer"
        case .poster:
            return "Poster"
        case .thumbnail:
            return "Video thumbnail"
        case .presentation:
            return "Presentation"
        }
    }

    var size: CGSize {
        switch self {
        case .instagramPost:
            return CGSize(width: 1080, height: 1080)
        case .instagramPortrait:
            return CGSize(width: 1080, height: 1350)
        case .story:
            return CGSize(width: 1080, height: 1920)
        case .flyer:
            return CGSize(width: 1275, height: 1650)
        case .poster:
            return CGSize(width: 1650, height: 2550)
        case .thumbnail:
            return CGSize(width: 1280, height: 720)
        case .presentation:
            return CGSize(width: 1920, height: 1080)
        }
    }
}

extension DesignElement {
    static func newText(_ string: String, fontSize: Double, page: CGSize) -> DesignElement {
        var element = DesignElement(kind: .text)
        element.width = page.width * 0.8
        element.height = fontSize * 1.6
        element.x = (page.width - element.width) / 2
        element.y = (page.height - element.height) / 2
        element.text.string = string
        element.text.size = fontSize
        element.fill = .none
        return element
    }

    static func newShape(_ kind: DesignElementKind, page: CGSize) -> DesignElement {
        var element = DesignElement(kind: kind)
        let side = min(page.width, page.height) * 0.3
        element.width = side
        element.height = side

        if kind == .line || kind == .arrow {
            element.height = 24
            element.stroke = .black
            element.strokeWidth = 8
            element.fill = .none
        }

        element.x = (page.width - element.width) / 2
        element.y = (page.height - element.height) / 2
        return element
    }

    static func newImage(file: String, natural: CGSize, page: CGSize) -> DesignElement {
        var element = DesignElement(kind: .image)
        element.image.file = file
        element.fill = .none

        let maxWidth = page.width * 0.7
        let maxHeight = page.height * 0.7
        var targetWidth: Double
        var targetHeight: Double

        if natural.width <= 0 || natural.height <= 0 {
            let side = min(page.width, page.height) * 0.5
            targetWidth = side
            targetHeight = side
        } else {
            let scale = min(1, min(maxWidth / natural.width, maxHeight / natural.height))
            targetWidth = natural.width * scale
            targetHeight = natural.height * scale
        }

        element.width = targetWidth
        element.height = targetHeight
        element.x = (page.width - targetWidth) / 2
        element.y = (page.height - targetHeight) / 2
        return element
    }
}

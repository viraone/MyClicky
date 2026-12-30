import Foundation
import CoreGraphics

enum DesignCollage: Int, CaseIterable, Identifiable {
    case two = 2, three = 3, four = 4, six = 6

    var id: Int { rawValue }
    var title: String { "\(rawValue) photos" }

    func elements(page: CGSize) -> [DesignElement] {
        let gap = Double(page.width) * 0.02
        let w = Double(page.width)
        let h = Double(page.height)
        switch self {
        case .two:
            let ew = (w - gap) / 2
            return [el(0, 0, ew, h), el(ew + gap, 0, ew, h)]
        case .three:
            let lw = (w - gap) / 2
            let rw = w - lw - gap
            let rh = (h - gap) / 2
            return [
                el(0, 0, lw, h),
                el(lw + gap, 0, rw, rh),
                el(lw + gap, rh + gap, rw, rh),
            ]
        case .four:
            let ew = (w - gap) / 2
            let eh = (h - gap) / 2
            return [
                el(0, 0, ew, eh),
                el(ew + gap, 0, ew, eh),
                el(0, eh + gap, ew, eh),
                el(ew + gap, eh + gap, ew, eh),
            ]
        case .six:
            let ew = (w - gap) / 2
            let eh = (h - 2 * gap) / 3
            return [
                el(0, 0, ew, eh),
                el(ew + gap, 0, ew, eh),
                el(0, eh + gap, ew, eh),
                el(ew + gap, eh + gap, ew, eh),
                el(0, 2 * (eh + gap), ew, eh),
                el(ew + gap, 2 * (eh + gap), ew, eh),
            ]
        }
    }

    private func el(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> DesignElement {
        var el = DesignElement(kind: .image)
        el.x = x
        el.y = y
        el.width = width
        el.height = height
        el.fill = .none
        return el
    }
}

enum DesignBulk {
    static func parseCSV(_ text: String) -> [[String: String]] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var rows: [[String]] = []
        var fields: [String] = []
        var field = ""
        var inQuotes = false
        var row: [String] = []
        var atStart = true
        var chars = Array(normalized)[...]
        while let ch = chars.popFirst() {
            if inQuotes {
                if ch != "\"" {
                    field.append(ch)
                } else if chars.first == "\"" {
                    field.append(chars.removeFirst())   // "" inside quotes is one quote
                } else {
                    inQuotes = false
                }
                continue
            }
            switch ch {
            case "\"":
                if atStart { inQuotes = true; atStart = false }
                else { field.append("\""); atStart = false }
            case ",":
                fields.append(field); field = ""; atStart = true
            case "\n":
                fields.append(field); field = ""
                row = fields; fields = []
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                atStart = true
            default:
                field.append(ch); atStart = false
            }
        }
        fields.append(field)
        row = fields
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        guard rows.count > 1 else { return [] }
        let headers = rows[0]
        return rows.dropFirst().map { r in
            var dict: [String: String] = [:]
            for (i, h) in headers.enumerated() {
                dict[h] = i < r.count ? r[i] : ""
            }
            return dict
        }
    }

    static func placeholders(in doc: DesignDocument) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for page in doc.pages {
            for el in page.elements {
                for name in extractNames(el.text.string + " " + el.qrText) {
                    if !seen.contains(name) {
                        seen.insert(name)
                        result.append(name)
                    }
                }
            }
        }
        return result
    }

    static func fill(_ page: DesignPage, row: [String: String]) -> DesignPage {
        var result = page
        result.id = UUID()
        result.elements = page.elements.map { el in
            var e = el
            e.id = UUID()
            e.text.string = replace(e.text.string, row)
            e.qrText = replace(e.qrText, row)
            return e
        }
        return result
    }

    static func apply(_ doc: DesignDocument, rows: [[String: String]]) -> DesignDocument {
        guard !rows.isEmpty else { return doc }
        var result = doc
        var newPages: [DesignPage] = []
        for row in rows {
            for page in doc.pages {
                newPages.append(fill(page, row: row))
            }
        }
        result.pages = newPages
        return result
    }

    private static func extractNames(_ text: String) -> [String] {
        var names: [String] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            let afterOpen = rest[open.upperBound...]
            guard let close = afterOpen.range(of: "}}") else { break }
            names.append(String(afterOpen[..<close.lowerBound]))
            rest = afterOpen[close.upperBound...]
        }
        return names
    }

    private static func replace(_ text: String, _ row: [String: String]) -> String {
        var result = text
        for name in extractNames(text) {
            if let value = row[name] {
                result = result.replacingOccurrences(of: "{{\(name)}}", with: value)
            }
        }
        return result
    }
}

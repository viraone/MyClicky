import Foundation
import CoreGraphics

/// Lays a page out again for another size, instead of only shrinking it into the middle.
enum DesignReflow {
    private static func isFullPage(_ e: DesignElement, _ page: CGSize) -> Bool {
        e.width >= 0.95 * page.width && e.height >= 0.95 * page.height
    }

    static func bands(_ elements: [DesignElement], page: CGSize) -> [[Int]] {
        var indices: [Int] = []
        for (i, e) in elements.enumerated() {
            if !isFullPage(e, page) {
                indices.append(i)
            }
        }
        indices.sort { a, b in
            let ya = elements[a].y
            let yb = elements[b].y
            if ya != yb { return ya < yb }
            return a < b
        }
        var result: [[Int]] = []
        var current: [Int] = []
        var bottom: Double = -Double.infinity
        for i in indices {
            let e = elements[i]
            if current.isEmpty || e.y < bottom {
                current.append(i)
                bottom = max(bottom, e.y + e.height)
            } else {
                result.append(current.sorted())
                current = [i]
                bottom = e.y + e.height
            }
        }
        if !current.isEmpty {
            result.append(current.sorted())
        }
        return result
    }

    static func reflow(_ page: DesignPage, from old: CGSize, to new: CGSize) -> DesignPage {
        guard old.width > 0, old.height > 0 else { return page }
        let s = min(new.width / old.width, new.height / old.height)
        var result = page
        let bandIndices = bands(page.elements, page: old)

        var tops: [Double] = []
        var heights: [Double] = []
        for band in bandIndices {
            let top = band.map { page.elements[$0].y }.min() ?? 0
            let maxBottom = band.map { page.elements[$0].y + page.elements[$0].height }.max() ?? 0
            tops.append(top)
            heights.append(maxBottom - top)
        }

        let used = heights.reduce(0, +)
        let free = old.height - used

        var newTops: [Double] = []
        if free > 0 {
            let k = (new.height - used * s) / free
            for i in 0..<bandIndices.count {
                if i == 0 {
                    newTops.append(tops[i] * k)
                } else {
                    let gap = tops[i] - (tops[i - 1] + heights[i - 1])
                    newTops.append(newTops[i - 1] + heights[i - 1] * s + gap * k)
                }
            }
        } else {
            let offset = (new.height - old.height * s) / 2
            for i in 0..<bandIndices.count {
                newTops.append(offset + tops[i] * s)
            }
        }

        var elementToBand: [Int: Int] = [:]
        for (i, band) in bandIndices.enumerated() {
            for idx in band {
                elementToBand[idx] = i
            }
        }

        for i in 0..<result.elements.count {
            var e = result.elements[i]
            if isFullPage(page.elements[i], old) {
                e.x = 0
                e.y = 0
                e.width = new.width
                e.height = new.height
            } else if let bandIdx = elementToBand[i] {
                let orig = page.elements[i]
                e.x = new.width / 2 + (orig.x - old.width / 2) * s
                e.y = newTops[bandIdx] + (orig.y - tops[bandIdx]) * s
                e.width *= s
                e.height *= s
                e.strokeWidth *= s
                e.cornerRadius *= s
                e.text.size *= s
                e.text.outlineWidth *= s
                e.text.letterSpacing *= s
                if e.kind == .rectangle && orig.width >= 0.95 * old.width {
                    e.x = 0
                    e.width = new.width
                }
            }
            result.elements[i] = e
        }
        return result
    }

    static func document(_ doc: DesignDocument, for preset: DesignSizePreset) -> DesignDocument {
        var copy = doc
        copy.id = UUID()
        copy.name = "\(doc.name) – \(preset.title)"
        copy.width = preset.size.width
        copy.height = preset.size.height
        copy.pages = doc.pages.map { reflow($0, from: doc.size, to: preset.size) }
        return copy
    }
}

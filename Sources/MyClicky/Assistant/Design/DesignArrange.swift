import Foundation
import CoreGraphics

enum DesignAlign: String, CaseIterable {
    case left, centerX, right, top, centerY, bottom
}

enum DesignAxis {
    case horizontal, vertical
}

enum DesignArrange {

    static func expanded(_ ids: Set<UUID>, in page: DesignPage) -> Set<UUID> {
        var result = ids
        let groupIDs = Set(page.elements.filter { ids.contains($0.id) }.compactMap { $0.groupID })
        for element in page.elements {
            if let gid = element.groupID, groupIDs.contains(gid) {
                result.insert(element.id)
            }
        }
        return result
    }

    static func bringToFront(_ ids: Set<UUID>, in page: inout DesignPage) {
        let selected = page.elements.filter { ids.contains($0.id) }
        let rest = page.elements.filter { !ids.contains($0.id) }
        page.elements = rest + selected
    }

    static func sendToBack(_ ids: Set<UUID>, in page: inout DesignPage) {
        let selected = page.elements.filter { ids.contains($0.id) }
        let rest = page.elements.filter { !ids.contains($0.id) }
        page.elements = selected + rest
    }

    static func bringForward(_ ids: Set<UUID>, in page: inout DesignPage) {
        var elements = page.elements
        var i = elements.count - 2
        while i >= 0 {
            if ids.contains(elements[i].id) && !ids.contains(elements[i + 1].id) {
                elements.swapAt(i, i + 1)
            }
            i -= 1
        }
        page.elements = elements
    }

    static func sendBackward(_ ids: Set<UUID>, in page: inout DesignPage) {
        var elements = page.elements
        var i = 1
        while i < elements.count {
            if ids.contains(elements[i].id) && !ids.contains(elements[i - 1].id) {
                elements.swapAt(i, i - 1)
            }
            i += 1
        }
        page.elements = elements
    }

    static func group(_ ids: Set<UUID>, in page: inout DesignPage) {
        guard ids.count >= 2 else { return }
        let newGroupID = UUID()
        for i in page.elements.indices where ids.contains(page.elements[i].id) {
            page.elements[i].groupID = newGroupID
        }
    }

    static func ungroup(_ ids: Set<UUID>, in page: inout DesignPage) {
        for i in page.elements.indices where ids.contains(page.elements[i].id) {
            page.elements[i].groupID = nil
        }
    }

    static func delete(_ ids: Set<UUID>, from page: inout DesignPage) {
        page.elements.removeAll { ids.contains($0.id) && !$0.locked }
    }

    static func duplicate(_ ids: Set<UUID>, in page: inout DesignPage) -> Set<UUID> {
        let selected = page.elements.filter { ids.contains($0.id) }
        let groupMap: [UUID?: UUID] = {
            var map: [UUID?: UUID] = [:]
            for el in selected {
                if let gid = el.groupID {
                    if map[gid] == nil {
                        map[gid] = UUID()
                    }
                }
            }
            return map
        }()

        var newIDs = Set<UUID>()
        var newElements: [DesignElement] = []

        for el in selected {
            var copy = el
            let newID = UUID()
            newIDs.insert(newID)
            copy.id = newID
            copy.x += 24
            copy.y += 24
            copy.locked = false
            if let gid = el.groupID, let newGID = groupMap[gid] {
                copy.groupID = newGID
            }
            newElements.append(copy)
        }

        page.elements.append(contentsOf: newElements)
        return newIDs
    }

    static func move(_ ids: Set<UUID>, dx: Double, dy: Double, in page: inout DesignPage) {
        for i in page.elements.indices where ids.contains(page.elements[i].id) && !page.elements[i].locked {
            page.elements[i].x += dx
            page.elements[i].y += dy
        }
    }

    static func bounds(_ element: DesignElement) -> CGRect {
        let center = CGPoint(x: element.x + element.frame.width / 2,
                             y: element.y + element.frame.height / 2)
        let rad = element.rotation * .pi / 180.0
        let cosA = cos(rad)
        let sinA = sin(rad)
        let hw = element.frame.width / 2
        let hh = element.frame.height / 2

        let corners: [(CGFloat, CGFloat)] = [
            (-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)
        ]

        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude

        for (cx, cy) in corners {
            let rx = cx * cosA - cy * sinA + center.x
            let ry = cx * sinA + cy * cosA + center.y
            minX = min(minX, rx)
            minY = min(minY, ry)
            maxX = max(maxX, rx)
            maxY = max(maxY, ry)
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    static func bounds(_ ids: Set<UUID>, in page: DesignPage) -> CGRect? {
        var union: CGRect?
        for element in page.elements where ids.contains(element.id) {
            let b = bounds(element)
            if union == nil {
                union = b
            } else {
                union = union!.union(b)
            }
        }
        return union
    }

    static func align(_ ids: Set<UUID>, _ align: DesignAlign, pageSize: CGSize, in page: inout DesignPage) {
        let selected = page.elements.filter { ids.contains($0.id) }
        guard !selected.isEmpty else { return }

        if selected.count == 1 {
            guard let el = selected.first, !el.locked else { return }
            let b = bounds(el)
            let dx: Double
            let dy: Double
            switch align {
            case .left:    dx = -b.minX; dy = 0
            case .centerX: dx = (Double(pageSize.width) - b.midX); dy = 0
            case .right:   dx = Double(pageSize.width) - b.maxX; dy = 0
            case .top:     dx = 0; dy = -b.minY
            case .centerY: dx = 0; dy = (Double(pageSize.height) - b.midY)
            case .bottom:  dx = 0; dy = Double(pageSize.height) - b.maxY
            }
            if dx != 0 || dy != 0 {
                for i in page.elements.indices where page.elements[i].id == el.id {
                    page.elements[i].x += dx
                    page.elements[i].y += dy
                }
            }
        } else {
            guard let unionBounds = bounds(ids, in: page) else { return }
            for el in selected where !el.locked {
                let b = bounds(el)
                let dx: Double
                let dy: Double
                switch align {
                case .left:    dx = Double(unionBounds.minX) - b.minX; dy = 0
                case .centerX: dx = Double(unionBounds.midX) - b.midX; dy = 0
                case .right:   dx = Double(unionBounds.maxX) - b.maxX; dy = 0
                case .top:     dx = 0; dy = Double(unionBounds.minY) - b.minY
                case .centerY: dx = 0; dy = Double(unionBounds.midY) - b.midY
                case .bottom:  dx = 0; dy = Double(unionBounds.maxY) - b.maxY
                }
                if dx != 0 || dy != 0 {
                    for i in page.elements.indices where page.elements[i].id == el.id {
                        page.elements[i].x += dx
                        page.elements[i].y += dy
                    }
                }
            }
        }
    }

    static func distribute(_ ids: Set<UUID>, _ axis: DesignAxis, in page: inout DesignPage) {
        let selected = page.elements.filter { ids.contains($0.id) }
        guard selected.count >= 3 else { return }

        let sorted: [DesignElement]
        switch axis {
        case .horizontal:
            sorted = selected.sorted { bounds($0).minX < bounds($1).minX }
        case .vertical:
            sorted = selected.sorted { bounds($0).minY < bounds($1).minY }
        }

        let first = sorted.first!
        let last = sorted.last!

        switch axis {
        case .horizontal:
            let firstBounds = bounds(first)
            let lastBounds = bounds(last)
            let totalSpan = Double(lastBounds.minX - firstBounds.maxX)
            let totalWidth = sorted.dropFirst().dropLast().reduce(0.0) { $0 + Double(bounds($1).width) }
            let gap = (totalSpan - totalWidth) / Double(sorted.count - 2)
            var currentX = Double(firstBounds.maxX) + gap
            for el in sorted.dropFirst().dropLast() {
                let b = bounds(el)
                let dx = currentX - Double(b.minX)
                if dx != 0 && !el.locked {
                    for i in page.elements.indices where page.elements[i].id == el.id {
                        page.elements[i].x += dx
                    }
                }
                currentX += Double(b.width) + gap
            }
        case .vertical:
            let firstBounds = bounds(first)
            let lastBounds = bounds(last)
            let totalSpan = Double(lastBounds.minY - firstBounds.maxY)
            let totalHeight = sorted.dropFirst().dropLast().reduce(0.0) { $0 + Double(bounds($1).height) }
            let gap = (totalSpan - totalHeight) / Double(sorted.count - 2)
            var currentY = Double(firstBounds.maxY) + gap
            for el in sorted.dropFirst().dropLast() {
                let b = bounds(el)
                let dy = currentY - Double(b.minY)
                if dy != 0 && !el.locked {
                    for i in page.elements.indices where page.elements[i].id == el.id {
                        page.elements[i].y += dy
                    }
                }
                currentY += Double(b.height) + gap
            }
        }
    }

    static func pasteStyle(from source: DesignElement, to ids: Set<UUID>, in page: inout DesignPage) {
        for i in page.elements.indices where ids.contains(page.elements[i].id) && !page.elements[i].locked {
            page.elements[i].opacity = source.opacity
            page.elements[i].fill = source.fill
            page.elements[i].stroke = source.stroke
            page.elements[i].strokeWidth = source.strokeWidth
            page.elements[i].cornerRadius = source.cornerRadius
            page.elements[i].shadow = source.shadow
            let string = page.elements[i].text.string
            page.elements[i].text = source.text
            page.elements[i].text.string = string
        }
    }
}

import Foundation
import CoreGraphics

/// Adds one more card to a grid of matching cards (for example another performer) and re-arranges the grid.
enum DesignChatCards {
    private struct Card {
        var elements: [DesignElement]
        var cell: CGRect
    }

    private struct GroupKey: Hashable {
        var width: Int
        var height: Int
    }

    static func add(name: String, pictureFile: String?, to page: inout DesignPage, size: CGSize) -> Bool {
        let pageArea = size.width * size.height
        guard pageArea > 0 else { return false }

        // 1. Find rectangles of a matching size that form a non-overlapping group.
        var anchors = anchors(in: page, size: size)
        guard !anchors.isEmpty else { return false }

        // 2. Order anchors by row, then left to right.
        anchors.sort { lhs, rhs in
            let lhsRow = Int((lhs.y / 20).rounded())
            let rhsRow = Int((rhs.y / 20).rounded())
            if lhsRow != rhsRow {
                return lhsRow < rhsRow
            }
            return lhs.x < rhs.x
        }

        // 3. Build one card per anchor and check they all have the same element count.
        var cards: [Card] = []
        for anchor in anchors {
            let anchorFrame = anchor.frame
            let anchorArea = anchorFrame.width * anchorFrame.height
            let expanded = anchorFrame.insetBy(dx: -16, dy: -16)
            let elements = page.elements.filter { element in
                let frame = element.frame
                let center = CGPoint(x: frame.midX, y: frame.midY)
                let elementArea = frame.width * frame.height
                return expanded.contains(center) && elementArea <= anchorArea * 1.2
            }
            let cell = elements.reduce(CGRect.null) { $0.union($1.frame) }
            cards.append(Card(elements: elements, cell: cell))
        }
        guard let elementCount = cards.first?.elements.count else { return false }
        guard cards.allSatisfy({ $0.elements.count == elementCount }) else { return false }
        guard elementCount > 0 else { return false }

        // 4. Choose the column count that gives the largest scale.
        let n = cards.count + 1
        let cardW = cards[0].cell.width
        let cardH = cards[0].cell.height
        guard cardW > 0, cardH > 0 else { return false }
        let area = cards.reduce(CGRect.null) { $0.union($1.cell) }
        let gap: CGFloat = 16

        var bestCols = 1
        var bestScale = -CGFloat.greatestFiniteMagnitude
        for candidateCols in 1...n {
            let candidateRows = (n + candidateCols - 1) / candidateCols
            let widthScale = (area.width - CGFloat(candidateCols - 1) * gap) / (CGFloat(candidateCols) * cardW)
            let heightScale = (area.height - CGFloat(candidateRows - 1) * gap) / (CGFloat(candidateRows) * cardH)
            let candidateScale = min(min(widthScale, heightScale), 1)
            if candidateScale > bestScale {
                bestScale = candidateScale
                bestCols = candidateCols
            }
        }

        let cols = bestCols
        let rows = (n + cols - 1) / cols
        let scale = bestScale

        // 5. Slot positions for the new grid.
        let cardWidth = cardW * scale
        let cardHeight = cardH * scale
        let blockHeight = CGFloat(rows) * cardHeight + CGFloat(rows - 1) * gap

        func slot(_ index: Int) -> CGRect {
            let row = index / cols
            let inRow = min(cols, n - row * cols)
            let rowWidth = CGFloat(inRow) * cardWidth + CGFloat(inRow - 1) * gap
            let x = area.midX - rowWidth / 2 + CGFloat(index - row * cols) * (cardWidth + gap)
            let y = area.minY + (area.height - blockHeight) / 2 + CGFloat(row) * (cardHeight + gap)
            return CGRect(x: x, y: y, width: cardWidth, height: cardHeight)
        }

        // 7. Build the new card from moved copies of the last card.
        let newSlot = slot(n - 1)
        let lastCard = cards[cards.count - 1]
        var copies = moved(lastCard.elements, from: lastCard.cell, to: newSlot, scale: scale)

        for index in copies.indices {
            copies[index].id = UUID()
        }
        if copies.contains(where: { $0.groupID != nil }) {
            let groupID = UUID()
            for index in copies.indices {
                if copies[index].groupID != nil {
                    copies[index].groupID = groupID
                }
            }
        }

        if let textIndex = copies.firstIndex(where: { $0.kind == .text }) {
            var textCopy = copies[textIndex]
            let oldString = textCopy.text.string
            let newString = oldString == oldString.uppercased() ? name.uppercased() : name
            textCopy.text.string = newString
            if textCopy.text.alignment == .center {
                textCopy.x = Double(newSlot.minX)
                textCopy.width = Double(newSlot.width)
            }
            let characterCount = Double(newString.count)
            if characterCount > 0, characterCount * textCopy.text.size * 0.6 > textCopy.width {
                textCopy.text.size = textCopy.width / (characterCount * 0.6)
            }
            copies[textIndex] = textCopy
        }

        for index in copies.indices {
            if copies[index].kind == .image {
                copies[index].image.file = pictureFile ?? ""
            }
        }

        // 8. Replace the existing cards in place and append the new card.
        var movedByID: [UUID: DesignElement] = [:]
        for (index, card) in cards.enumerated() {
            let movedElements = moved(card.elements, from: card.cell, to: slot(index), scale: scale)
            for element in movedElements {
                movedByID[element.id] = element
            }
        }
        page.elements = page.elements.map { movedByID[$0.id] ?? $0 }
        page.elements.append(contentsOf: copies)
        return true
    }

    static func swap(_ first: String, _ second: String, in page: inout DesignPage, size: CGSize) -> Bool {
        let pageArea = size.width * size.height
        guard pageArea > 0 else { return false }
        let anchors = anchors(in: page, size: size)
        guard !anchors.isEmpty else { return false }

        let targetFirst = first.trimmingCharacters(in: .whitespaces).lowercased()
        let targetSecond = second.trimmingCharacters(in: .whitespaces).lowercased()
        guard !targetFirst.isEmpty, !targetSecond.isEmpty else { return false }

        func cardIndex(for name: String) -> Int? {
            for (index, anchor) in anchors.enumerated() {
                let anchorFrame = anchor.frame
                let anchorArea = anchorFrame.width * anchorFrame.height
                let expanded = anchorFrame.insetBy(dx: -16, dy: -16)
                let members = page.elements.filter { element in
                    let frame = element.frame
                    let center = CGPoint(x: frame.midX, y: frame.midY)
                    let elementArea = frame.width * frame.height
                    return expanded.contains(center) && elementArea <= anchorArea * 1.2
                }
                if members.contains(where: { element in
                    guard element.kind == .text else { return false }
                    return element.text.string.trimmingCharacters(in: .whitespaces).lowercased() == name
                }) {
                    return index
                }
            }
            return nil
        }

        guard let indexA = cardIndex(for: targetFirst),
              let indexB = cardIndex(for: targetSecond),
              indexA != indexB else { return false }

        let anchorA = anchors[indexA]
        let anchorB = anchors[indexB]
        let dx = anchorB.x - anchorA.x
        let dy = anchorB.y - anchorA.y

        func memberIDs(of anchor: DesignElement) -> Set<UUID> {
            let anchorFrame = anchor.frame
            let anchorArea = anchorFrame.width * anchorFrame.height
            let expanded = anchorFrame.insetBy(dx: -16, dy: -16)
            return Set(page.elements.filter { element in
                let frame = element.frame
                let center = CGPoint(x: frame.midX, y: frame.midY)
                let elementArea = frame.width * frame.height
                return expanded.contains(center) && elementArea <= anchorArea * 1.2
            }.map(\.id))
        }

        let idsA = memberIDs(of: anchorA)
        let idsB = memberIDs(of: anchorB)

        for index in page.elements.indices {
            let id = page.elements[index].id
            if idsA.contains(id) {
                page.elements[index].x += Double(dx)
                page.elements[index].y += Double(dy)
            } else if idsB.contains(id) {
                page.elements[index].x -= Double(dx)
                page.elements[index].y -= Double(dy)
            }
        }
        return true
    }

    private static func anchors(in page: DesignPage, size: CGSize) -> [DesignElement] {
        let pageArea = size.width * size.height
        guard pageArea > 0 else { return [] }
        var grouped: [GroupKey: [DesignElement]] = [:]
        var keyOrder: [GroupKey] = []
        for element in page.elements where element.kind == .rectangle {
            let frame = element.frame
            let rectangleArea = frame.width * frame.height
            let share = rectangleArea / pageArea
            guard share >= 0.04, share <= 0.5 else { continue }
            let key = GroupKey(
                width: Int(frame.width.rounded()),
                height: Int(frame.height.rounded())
            )
            if grouped[key] == nil {
                keyOrder.append(key)
            }
            grouped[key, default: []].append(element)
        }
        var best: [DesignElement] = []
        var bestScore: CGFloat = -1
        for key in keyOrder {
            guard let group = grouped[key], group.count >= 2 else { continue }
            guard !overlaps(group) else { continue }
            let groupArea = CGFloat(key.width) * CGFloat(key.height)
            let score = CGFloat(group.count) * groupArea
            if score > bestScore {
                bestScore = score
                best = group
            }
        }
        return best
    }

    private static func overlaps(_ elements: [DesignElement]) -> Bool {
        for i in elements.indices {
            guard i + 1 < elements.count else { continue }
            let frame = elements[i].frame
            for j in (i + 1)..<elements.count {
                let intersection = frame.intersection(elements[j].frame)
                if !intersection.isNull && intersection.width > 0 && intersection.height > 0 {
                    return true
                }
            }
        }
        return false
    }

    // 6. Pure move of one card's elements from its cell to a slot.
    private static func moved(
        _ elements: [DesignElement],
        from cell: CGRect,
        to slot: CGRect,
        scale: CGFloat
    ) -> [DesignElement] {
        elements.map { element in
            var result = element
            result.x = Double(slot.origin.x + (CGFloat(element.x) - cell.origin.x) * scale)
            result.y = Double(slot.origin.y + (CGFloat(element.y) - cell.origin.y) * scale)
            result.width = Double(CGFloat(element.width) * scale)
            result.height = Double(CGFloat(element.height) * scale)
            result.strokeWidth = Double(CGFloat(element.strokeWidth) * scale)
            result.cornerRadius = Double(CGFloat(element.cornerRadius) * scale)
            result.text.size = Double(CGFloat(element.text.size) * scale)
            result.text.outlineWidth = Double(CGFloat(element.text.outlineWidth) * scale)
            result.text.letterSpacing = Double(CGFloat(element.text.letterSpacing) * scale)
            return result
        }
    }
}

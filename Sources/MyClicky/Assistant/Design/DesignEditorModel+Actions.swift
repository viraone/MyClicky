import AppKit

@MainActor
private enum DesignClipboard {
    static var style: DesignElement?
    static var elements: [DesignElement] = []
}

extension DesignEditorModel {

    func deleteSelection() {
        let ids = selection
        changePage { DesignArrange.delete(ids, from: &$0) }
    }

    func duplicateSelection() {
        let ids = selection
        changePage { page in
            selection = DesignArrange.duplicate(ids, in: &page)
        }
    }

    func copySelection() {
        DesignClipboard.elements = page.elements.filter { selection.contains($0.id) }
    }

    func pasteClipboard() {
        guard !DesignClipboard.elements.isEmpty else { return }
        let newIds = Set(DesignClipboard.elements.map { _ in UUID() })
        changePage { page in
            for (element, newId) in zip(DesignClipboard.elements, newIds) {
                var copy = element
                copy.id = newId
                copy.x += 20
                copy.y += 20
                copy.locked = false
                page.elements.append(copy)
            }
        }
        selection = newIds
    }

    func bringToFront() {
        let ids = selection
        changePage { DesignArrange.bringToFront(ids, in: &$0) }
    }

    func sendToBack() {
        let ids = selection
        changePage { DesignArrange.sendToBack(ids, in: &$0) }
    }

    func bringForward() {
        let ids = selection
        changePage { DesignArrange.bringForward(ids, in: &$0) }
    }

    func sendBackward() {
        let ids = selection
        changePage { DesignArrange.sendBackward(ids, in: &$0) }
    }

    func groupSelection() {
        let ids = selection
        changePage { DesignArrange.group(ids, in: &$0) }
    }

    func ungroupSelection() {
        let ids = selection
        changePage { DesignArrange.ungroup(ids, in: &$0) }
    }

    func selectAll() {
        selection = Set(page.elements.filter { !$0.locked }.map { $0.id })
    }

    func select(_ id: UUID?, extend: Bool) {
        guard let id else {
            if !extend { selection = [] }
            return
        }
        let ids = DesignArrange.expanded([id], in: page)
        if extend {
            if ids.isSubset(of: selection) {
                selection.subtract(ids)
            } else {
                selection.formUnion(ids)
            }
        } else {
            selection = ids
        }
    }

    func nudge(dx: Double, dy: Double) {
        let ids = selection
        changePage { DesignArrange.move(ids, dx: dx, dy: dy, in: &$0) }
    }

    func align(_ a: DesignAlign) {
        let ids = selection
        changePage { DesignArrange.align(ids, a, pageSize: document.size, in: &$0) }
    }

    func distribute(_ axis: DesignAxis) {
        let ids = selection
        changePage { DesignArrange.distribute(ids, axis, in: &$0) }
    }

    func toggleLock() {
        let ids = selection
        let anyUnlocked = page.elements.contains { ids.contains($0.id) && !$0.locked }
        changePage { page in
            for i in page.elements.indices where ids.contains(page.elements[i].id) {
                page.elements[i].locked = anyUnlocked
            }
        }
    }

    func flipHorizontal() {
        updateSelected { $0.flipH.toggle() }
    }

    func flipVertical() {
        updateSelected { $0.flipV.toggle() }
    }

    func copyStyle() {
        DesignClipboard.style = page.elements.first { selection.contains($0.id) }
    }

    var hasCopiedStyle: Bool {
        DesignClipboard.style != nil
    }

    func pasteStyle() {
        guard let style = DesignClipboard.style else { return }
        let ids = selection
        changePage { DesignArrange.pasteStyle(from: style, to: ids, in: &$0) }
    }

    func addPage() {
        change { doc in
            let newPage = DesignPage(background: .solid(.white), elements: [])
            doc.pages.insert(newPage, at: pageIndex + 1)
        }
        pageIndex += 1
        selection = []
    }

    func duplicatePage() {
        change { doc in
            var copy = doc.pages[pageIndex]
            copy.id = UUID()
            copy.elements = copy.elements.map { element in
                var e = element
                e.id = UUID()
                return e
            }
            doc.pages.insert(copy, at: pageIndex + 1)
        }
        pageIndex += 1
        selection = []
    }

    func deletePage() {
        guard document.pages.count > 1 else { return }
        change { doc in
            doc.pages.remove(at: pageIndex)
        }
        pageIndex = min(pageIndex, document.pages.count - 1)
        selection = []
    }

    func goToPage(_ i: Int) {
        pageIndex = max(0, min(i, document.pages.count - 1))
        selection = []
    }

    func setBackground(_ fill: DesignFill) {
        changePage { $0.background = fill }
    }

    func resize(width newW: Int, height newH: Int) {
        let w = Double(max(50, min(6000, newW)))
        let h = Double(max(50, min(6000, newH)))
        change { doc in
            let factor = min(w / doc.width, h / doc.height)
            let offsetX = (w - doc.width * factor) / 2
            let offsetY = (h - doc.height * factor) / 2
            for pi in doc.pages.indices {
                for ei in doc.pages[pi].elements.indices {
                    doc.pages[pi].elements[ei].x = doc.pages[pi].elements[ei].x * factor + offsetX
                    doc.pages[pi].elements[ei].y = doc.pages[pi].elements[ei].y * factor + offsetY
                    doc.pages[pi].elements[ei].width *= factor
                    doc.pages[pi].elements[ei].height *= factor
                    doc.pages[pi].elements[ei].text.size *= factor
                }
            }
            doc.width = w
            doc.height = h
        }
    }

    func applyCollage(_ collage: DesignCollage) {
        let size = document.size
        changePage { page in
            page.elements.append(contentsOf: collage.elements(page: size))
        }
    }

    /// A starter opens as its own new design; the one on screen stays saved.
    func applyStarter(_ starter: DesignStarter) {
        replace(with: starter.document())
    }

    /// "Design" on a screenshot: a new design the size of the picture, with the picture on it.
    func startFromImage(_ image: NSImage, name: String) {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("design-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: temp) }
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]),
              (try? png.write(to: temp)) != nil else {
            notice = "Couldn't open that picture."
            return
        }
        let fit = min(1, 6000 / Double(max(cg.width, cg.height)))
        var doc = DesignDocument()
        doc.name = name
        doc.width = Double(cg.width) * fit
        doc.height = Double(cg.height) * fit
        replace(with: doc)
        guard addImage(temp) else { return }
        updateSelected { element in
            element.x = 0
            element.y = 0
            element.width = doc.width
            element.height = doc.height
        }
    }

    func bulkCreate(csv: String) -> Int {
        let rows = DesignBulk.parseCSV(csv)
        guard !rows.isEmpty,
              !DesignBulk.placeholders(in: document).isEmpty else {
            notice = "Add {{name}} style fields to the design and give it a list with a header row."
            return 0
        }
        change { $0 = DesignBulk.apply($0, rows: rows) }
        pageIndex = 0
        selection = []
        return rows.count
    }
}

import AppKit
import SwiftUI

@MainActor
final class DesignEditorModel: ObservableObject {
    static let shared = DesignEditorModel()

    @Published private(set) var document: DesignDocument
    @Published var pageIndex = 0
    @Published var selection: Set<UUID> = []
    @Published var showGrid = false
    @Published var showRulers = true
    @Published var snapping = true
    @Published var drawingMode = false
    @Published var notice: String?
    @Published var brand: DesignBrandKit

    let root: URL
    private var undoStack: [DesignDocument] = []
    private var redoStack: [DesignDocument] = []
    private var gestureStart: DesignDocument?
    private var saveTask: Task<Void, Never>?

    init(root: URL = DesignStore.defaultRoot) {
        self.root = root
        DesignStore.registerFonts(root: root)
        brand = DesignStore.loadBrand(root: root)
        let docs = DesignStore.list(root: root)
        if let first = docs.first, let loaded = DesignStore.load(first.id, root: root) {
            document = loaded
        } else {
            document = DesignDocument.blank(.instagramPost)
        }
    }

    var page: DesignPage {
        document.pages[min(max(pageIndex, 0), document.pages.count - 1)]
    }

    var selected: [DesignElement] {
        page.elements.filter { selection.contains($0.id) }
    }

    var selectedElement: DesignElement? {
        selected.count == 1 ? selected[0] : nil
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var loader: DesignRenderer.ImageLoader {
        let docID = document.id
        let root = self.root
        return { file in
            DesignStore.loadImage(file: file, project: docID, root: root)
        }
    }

    func change(_ mutate: (inout DesignDocument) -> Void) {
        var doc = document
        let old = document
        mutate(&doc)
        guard doc != old else { return }
        if gestureStart == nil {
            undoStack.append(old)
            if undoStack.count > 60 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        document = doc
        scheduleSave()
    }

    func changePage(_ mutate: (inout DesignPage) -> Void) {
        change { doc in
            let idx = min(max(doc.pages.count - 1, 0), max(pageIndex, 0))
            guard !doc.pages.isEmpty else { return }
            mutate(&doc.pages[idx])
        }
    }

    func beginGesture() {
        if gestureStart == nil { gestureStart = document }
    }

    func endGesture() {
        guard let start = gestureStart else { return }
        gestureStart = nil
        guard start != document else { return }
        objectWillChange.send()
        undoStack.append(start)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(document)
        document = prev
        clampState()
        scheduleSave()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(document)
        document = next
        clampState()
        scheduleSave()
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        _ = DesignStore.save(document, root: root)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    func replace(with doc: DesignDocument) {
        saveNow()
        document = doc
        pageIndex = 0
        selection = []
        undoStack.removeAll()
        redoStack.removeAll()
        saveNow()
    }

    func open(_ id: UUID) {
        if let d = DesignStore.load(id, root: root) {
            replace(with: d)
        }
    }

    func newDocument(_ preset: DesignSizePreset) {
        replace(with: DesignDocument.blank(preset))
    }

    func update(_ id: UUID, _ mutate: (inout DesignElement) -> Void) {
        changePage { pg in
            guard let idx = pg.elements.firstIndex(where: { $0.id == id }),
                  !pg.elements[idx].locked else { return }
            mutate(&pg.elements[idx])
        }
    }

    func updateSelected(_ mutate: (inout DesignElement) -> Void) {
        changePage { pg in
            for idx in pg.elements.indices where selection.contains(pg.elements[idx].id) {
                if !pg.elements[idx].locked {
                    mutate(&pg.elements[idx])
                }
            }
        }
    }

    func add(_ element: DesignElement) {
        changePage { $0.elements.append(element) }
        selection = [element.id]
    }

    func addText(_ string: String, size: Double) {
        var el = DesignElement.newText(string, fontSize: size, page: document.size)
        el.text.fontName = brand.fontName
        add(el)
    }

    func addShape(_ kind: DesignElementKind) {
        add(DesignElement.newShape(kind, page: document.size))
    }

    func addImage(_ url: URL) -> Bool {
        guard let file = DesignStore.importAsset(url, project: document.id, root: root) else {
            notice = "Couldn't open that picture."
            return false
        }
        let natural = DesignStore.imageSize(file: file, project: document.id, root: root)
        guard natural.width > 0, natural.height > 0 else {
            notice = "Couldn't open that picture."
            return false
        }
        if let sel = selectedElement,
           sel.kind == .image,
           sel.image.file.isEmpty {
            update(sel.id) { $0.image.file = file }
            return true
        }
        add(DesignElement.newImage(file: file, natural: natural, page: document.size))
        return true
    }

    func addWidget(_ kind: DesignElementKind, icon: DesignIcon = .star) {
        var el = DesignElement.newShape(kind, page: document.size)
        el.icon = icon
        add(el)
    }

    func addDrawing(_ points: [CGPoint]) {
        guard points.count >= 2 else { return }
        let xs = points.map(\.x)
        let ys = points.map(\.y)
        let minX = xs.min()!, maxX = xs.max()!
        let minY = ys.min()!, maxY = ys.max()!
        let w = max(maxX - minX, 1)
        let h = max(maxY - minY, 1)
        let frame = CGRect(x: minX, y: minY, width: w, height: h)
        let normalized = points.map {
            DesignPoint(x: ($0.x - minX) / w, y: ($0.y - minY) / h)
        }
        var el = DesignElement.newShape(.drawing, page: document.size)
        el.frame = frame
        el.points = normalized
        el.fill = .none
        el.stroke = brand.colors.first ?? .black
        el.strokeWidth = 8
        add(el)
    }

    private func clampState() {
        pageIndex = min(max(pageIndex, 0), document.pages.count - 1)
        let ids = Set(page.elements.map(\.id))
        selection = selection.filter { ids.contains($0) }
    }
}

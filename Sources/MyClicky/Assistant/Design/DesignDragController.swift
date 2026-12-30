import SwiftUI

@MainActor
final class DesignDragController: ObservableObject {
    @Published var stroke: [CGPoint] = []
    @Published var guideX: [Double] = []
    @Published var guideY: [Double] = []

    private enum Mode {
        case idle
        case move(start: CGPoint, originals: [UUID: CGPoint], box: CGRect)
        case resize(DesignHandle, DesignElement)
        case rotate(UUID, CGPoint)
        case draw
    }

    private var mode: Mode = .idle
    private var tolerance: Double = 10

    var isActive: Bool {
        if case .idle = mode { return false }
        return true
    }

    func began(
        at p: CGPoint,
        tolerance: Double,
        rotateOffset: Double,
        extend: Bool,
        model: DesignEditorModel
    ) {
        self.tolerance = tolerance

        if model.drawingMode {
            mode = .draw
            stroke = [p]
            return
        }

        if let e = model.selectedElement, !e.locked {
            let center = CGPoint(x: e.frame.midX, y: e.frame.midY)
            let knob = DesignGeometry.rotate(
                CGPoint(x: e.frame.midX, y: e.frame.minY - rotateOffset),
                around: center,
                degrees: e.rotation
            )
            if distance(p, knob) <= tolerance {
                model.beginGesture()
                mode = .rotate(e.id, center)
                return
            }
            for h in DesignHandle.allCases {
                if distance(p, DesignGeometry.handlePoint(h, of: e)) <= tolerance {
                    model.beginGesture()
                    mode = .resize(h, e)
                    return
                }
            }
        }

        guard let hit = DesignGeometry.hitTest(p, in: model.page) else {
            model.select(nil, extend: extend)
            mode = .idle
            return
        }

        if extend {
            model.select(hit, extend: true)
        } else if !model.selection.contains(hit) {
            model.select(hit, extend: false)
        }

        var originals: [UUID: CGPoint] = [:]
        for e in model.selected where !e.locked {
            originals[e.id] = CGPoint(x: e.x, y: e.y)
        }
        guard !originals.isEmpty else {
            mode = .idle
            return
        }

        let box = originals.keys.reduce(into: CGRect.null) { result, id in
            guard let e = model.selected.first(where: { $0.id == id }) else { return }
            result = result.union(e.frame)
        }
        model.beginGesture()
        mode = .move(start: p, originals: originals, box: box)
    }

    func moved(to p: CGPoint, keepAspect: Bool, model: DesignEditorModel) {
        switch mode {
        case .draw:
            stroke.append(p)

        case .move(let start, let originals, let box):
            var dx = p.x - start.x
            var dy = p.y - start.y
            let moving = box.offsetBy(dx: dx, dy: dy)
            if model.snapping {
                let others = model.page.elements
                    .filter { !originals.keys.contains($0.id) }
                    .map(\.frame)
                let s = DesignGeometry.snap(
                    moving,
                    others: others,
                    pageSize: model.document.size,
                    grid: model.showGrid ? 50 : nil,
                    threshold: tolerance
                )
                dx += s.dx
                dy += s.dy
                guideX = s.vertical
                guideY = s.horizontal
            } else {
                guideX = []
                guideY = []
            }
            model.changePage { page in
                for idx in page.elements.indices {
                    guard let orig = originals[page.elements[idx].id] else { continue }
                    page.elements[idx].x = orig.x + dx
                    page.elements[idx].y = orig.y + dy
                }
            }

        case .resize(let handle, let original):
            let new = DesignGeometry.resize(
                original,
                handle: handle,
                to: p,
                keepAspect: keepAspect
            )
            model.update(original.id) { $0 = new }

        case .rotate(let id, let center):
            var angle = atan2(p.y - center.y, p.x - center.x) * 180 / .pi + 90
            let snapped = (angle / 15).rounded() * 15
            if abs(angle - snapped) < 4 {
                angle = snapped
            }
            angle = angle.truncatingRemainder(dividingBy: 360)
            if angle < 0 { angle += 360 }
            model.update(id) { $0.rotation = angle }

        case .idle:
            break
        }
    }

    func ended(model: DesignEditorModel) {
        if case .draw = mode {
            model.addDrawing(stroke)
            stroke = []
        } else if isActive {
            model.endGesture()
        }
        mode = .idle
        guideX = []
        guideY = []
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }
}

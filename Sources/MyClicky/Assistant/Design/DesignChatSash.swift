import AppKit
import SwiftUI

enum DesignChatWidth {
    static let normal: Double = 300
    static let minimum: Double = 260
    static let canvasMinimum: Double = 360
    static func clamp(_ wanted: Double, total: Double) -> Double {
        min(max(wanted, minimum), max(minimum, total - canvasMinimum))
    }
    static func closes(_ wanted: Double) -> Bool { wanted < minimum / 2 }
}

struct DesignChatSash: View {
    /// Points dragged to the LEFT since the drag began (positive = wider); nil when it ends.
    var onDrag: (CGFloat?) -> Void
    var onReset: () -> Void
    @State private var hovering = false
    @State private var dragging = false
    @State private var lit = false

    var body: some View {
        ZStack {
            Rectangle()
                .fill(lit ? Color.accentColor : Color(nsColor: .separatorColor))
                .frame(width: lit ? 4 : 1)
            DesignChatSashHandle(
                onHover: { entered in
                    hovering = entered
                    if entered && dragging { lit = true }
                },
                onDrag: { delta in
                    if delta != nil {
                        dragging = true
                        lit = true
                    } else {
                        dragging = false
                        lit = hovering
                    }
                    onDrag(delta)
                },
                onReset: onReset
            )
        }
        .frame(width: 6)
        .frame(maxHeight: .infinity)
        .help("Drag to resize. Double-click for the normal size.")
        .task(id: hovering) {
            if hovering {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { lit = true }
            } else if !dragging {
                lit = false
            }
        }
    }
}

struct DesignChatSashHandle: NSViewRepresentable {
    var onHover: (Bool) -> Void
    var onDrag: (CGFloat?) -> Void
    var onReset: () -> Void

    func makeNSView(context: Context) -> HandleView {
        let view = HandleView()
        view.onHover = onHover
        view.onDrag = onDrag
        view.onReset = onReset
        return view
    }

    func updateNSView(_ view: HandleView, context: Context) {
        view.onHover = onHover
        view.onDrag = onDrag
        view.onReset = onReset
    }

    static func dismantleNSView(_ view: HandleView, coordinator: ()) {
        view.finishDrag()
        view.discardCursorRects()
        view.onHover = nil
        view.onDrag = nil
        view.onReset = nil
    }

    final class HandleView: NSView {
        var onHover: ((Bool) -> Void)?
        var onDrag: ((CGFloat?) -> Void)?
        var onReset: (() -> Void)?
        private var startX: CGFloat?
        private var trackingArea: NSTrackingArea?

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) { onHover?(true) }
        override func mouseExited(with event: NSEvent) { onHover?(false) }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { onReset?(); return }
            startX = NSEvent.mouseLocation.x
            onDrag?(0)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let startX else { return }
            onDrag?(startX - NSEvent.mouseLocation.x)
        }

        override func mouseUp(with event: NSEvent) { finishDrag() }
        override func cancelOperation(_ sender: Any?) { finishDrag() }
        override func viewDidHide() { finishDrag() }
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow !== window { finishDrag() }
            super.viewWillMove(toWindow: newWindow)
        }

        func finishDrag() {
            guard startX != nil else { return }
            startX = nil
            onDrag?(nil)
        }
    }
}

import SwiftUI
import UniformTypeIdentifiers

struct DesignCanvasView: View {
    @ObservedObject var model: DesignEditorModel
    var zoom: Double
    @StateObject private var drag = DesignDragController()
    @State private var pressed = false
    private static let bleed: CGFloat = 36

    var body: some View {
        GeometryReader { geo in
            let margin: CGFloat = Self.bleed
            let doc = model.document
            let fit = min(
                (geo.size.width - margin * 2) / CGFloat(doc.width),
                (geo.size.height - margin * 2) / CGFloat(doc.height)
            )
            let scale = max(fit, 0.02) * CGFloat(zoom)
            ScrollView([.horizontal, .vertical]) {
                sheet(scale: scale)
                    .padding(margin)
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height)
            }
        }
        .background(Color.black.opacity(0.25))
    }

    @ViewBuilder
    private func sheet(scale: CGFloat) -> some View {
        let doc = model.document
        let W = CGFloat(doc.width) * scale
        let H = CGFloat(doc.height) * scale
        ZStack(alignment: .topLeading) {
            if let cg = DesignRenderer.render(
                page: model.page,
                size: model.document.size,
                scale: scale * 2,
                loader: model.loader
            ) {
                Image(decorative: cg, scale: 2)
                    .resizable()
                    .frame(width: W, height: H)
            }
            if model.showRulers {
                rulerH(width: W, scale: scale)
                    .offset(y: -18)
                rulerV(height: H, scale: scale)
                    .offset(x: -24)
            }
        }
        .frame(width: W, height: H)
        .contentShape(Rectangle())
        // Larger than the page, so handles and the rotate knob at its edges are not cut off.
        .overlay {
            Canvas { ctx, _ in
                var shifted = ctx
                shifted.translateBy(x: Self.bleed, y: Self.bleed)
                drawOverlays(shifted, scale: scale, width: W, height: H)
            }
            .padding(-Self.bleed)
            .allowsHitTesting(false)
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { v in
                    let shift = NSEvent.modifierFlags.contains(.shift)
                    if !pressed {
                        pressed = true
                        drag.began(
                            at: CGPoint(x: v.startLocation.x / scale, y: v.startLocation.y / scale),
                            tolerance: 9 / scale,
                            rotateOffset: 26 / scale,
                            extend: shift,
                            model: model
                        )
                    }
                    if v.translation != .zero {
                        let k = model.selectedElement?.kind
                        let locksAspect = k == .image || k == .text || k == .qr || k == .icon
                        drag.moved(
                            to: CGPoint(x: v.location.x / scale, y: v.location.y / scale),
                            keepAspect: locksAspect ? !shift : shift,
                            model: model
                        )
                    }
                }
                .onEnded { _ in
                    drag.ended(model: model)
                    pressed = false
                }
        )
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url {
                        Task { @MainActor in _ = model.addImage(url) }
                    }
                }
            }
            return !providers.isEmpty
        }
    }

    private func drawOverlays(_ ctx: GraphicsContext, scale: CGFloat, width: CGFloat, height: CGFloat) {
        if model.showGrid {
            drawGrid(ctx, scale: scale, width: width, height: height)
        }
        drawGuides(ctx, scale: scale, width: width, height: height)
        drawSelectionOutlines(ctx, scale: scale)
        drawHandles(ctx, scale: scale)
        drawDragStroke(ctx, scale: scale)
    }

    private func drawGrid(_ ctx: GraphicsContext, scale: CGFloat, width: CGFloat, height: CGFloat) {
        let step: CGFloat = 50 * scale
        guard step > 0 else { return }
        var x: CGFloat = 0
        while x <= width {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: height))
            ctx.stroke(path, with: .color(.white.opacity(0.25)), lineWidth: 0.25)
            x += step
        }
        var y: CGFloat = 0
        while y <= height {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: width, y: y))
            ctx.stroke(path, with: .color(.white.opacity(0.25)), lineWidth: 0.25)
            y += step
        }
    }

    private func drawGuides(_ ctx: GraphicsContext, scale: CGFloat, width: CGFloat, height: CGFloat) {
        for gx in drag.guideX {
            var p = Path()
            let px = CGFloat(gx) * scale
            p.move(to: CGPoint(x: px, y: 0))
            p.addLine(to: CGPoint(x: px, y: height))
            ctx.stroke(p, with: .color(.pink), lineWidth: 1)
        }
        for gy in drag.guideY {
            var p = Path()
            let py = CGFloat(gy) * scale
            p.move(to: CGPoint(x: 0, y: py))
            p.addLine(to: CGPoint(x: width, y: py))
            ctx.stroke(p, with: .color(.pink), lineWidth: 1)
        }
    }

    private func drawSelectionOutlines(_ ctx: GraphicsContext, scale: CGFloat) {
        for e in model.selected {
            let tl = DesignGeometry.handlePoint(.topLeft, of: e)
            let tr = DesignGeometry.handlePoint(.topRight, of: e)
            let br = DesignGeometry.handlePoint(.bottomRight, of: e)
            let bl = DesignGeometry.handlePoint(.bottomLeft, of: e)
            var path = Path()
            path.move(to: CGPoint(x: tl.x * scale, y: tl.y * scale))
            path.addLine(to: CGPoint(x: tr.x * scale, y: tr.y * scale))
            path.addLine(to: CGPoint(x: br.x * scale, y: br.y * scale))
            path.addLine(to: CGPoint(x: bl.x * scale, y: bl.y * scale))
            path.closeSubpath()
            ctx.stroke(path, with: .color(.accentColor), lineWidth: 1.5)
        }
    }

    private func drawHandles(_ ctx: GraphicsContext, scale: CGFloat) {
        guard let e = model.selectedElement, !e.locked else { return }
        let center = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let knobPage = DesignGeometry.rotate(
            CGPoint(x: e.frame.midX, y: e.frame.minY - 26 / scale),
            around: center,
            degrees: e.rotation
        )
        let topHandle = DesignGeometry.handlePoint(.top, of: e)
        var line = Path()
        line.move(to: CGPoint(x: topHandle.x * scale, y: topHandle.y * scale))
        line.addLine(to: CGPoint(x: knobPage.x * scale, y: knobPage.y * scale))
        ctx.stroke(line, with: .color(.accentColor), lineWidth: 1)
        let knobRect = CGRect(
            x: knobPage.x * scale - 5.5,
            y: knobPage.y * scale - 5.5,
            width: 11, height: 11
        )
        ctx.fill(Path(ellipseIn: knobRect), with: .color(.white))
        ctx.stroke(Path(ellipseIn: knobRect), with: .color(.accentColor), lineWidth: 1)
        for pt in DesignHandle.allCases {
            let hp = DesignGeometry.handlePoint(pt, of: e)
            let r = CGRect(
                x: hp.x * scale - 4.5,
                y: hp.y * scale - 4.5,
                width: 9, height: 9
            )
            ctx.fill(Path(r), with: .color(.white))
            ctx.stroke(Path(r), with: .color(.accentColor), lineWidth: 1)
        }
    }

    private func drawDragStroke(_ ctx: GraphicsContext, scale: CGFloat) {
        let stroke = drag.stroke
        guard stroke.count > 1 else { return }
        var path = Path()
        path.move(to: CGPoint(x: stroke[0].x * scale, y: stroke[0].y * scale))
        for pt in stroke.dropFirst() {
            path.addLine(to: CGPoint(x: pt.x * scale, y: pt.y * scale))
        }
        ctx.stroke(path, with: .color(.accentColor), lineWidth: 3)
    }

    private func rulerH(width: CGFloat, scale: CGFloat) -> some View {
        Canvas { ctx, _ in
            let step = rulerStep(scale)
            let pxStep = CGFloat(step) * scale
            var x: CGFloat = 0
            var page: Int = 0
            while x <= width {
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: 14))
                tick.addLine(to: CGPoint(x: x, y: 18))
                ctx.stroke(tick, with: .color(.secondary), lineWidth: 0.5)
                ctx.draw(
                    Text(verbatim: String(page)).font(.system(size: 8)).foregroundColor(.secondary),
                    at: CGPoint(x: x + 2, y: 7)
                )
                x += pxStep
                page += step
            }
        }
        .frame(width: width, height: 18)
    }

    private func rulerV(height: CGFloat, scale: CGFloat) -> some View {
        Canvas { ctx, _ in
            let step = rulerStep(scale)
            let pyStep = CGFloat(step) * scale
            var y: CGFloat = 0
            var page: Int = 0
            while y <= height {
                var tick = Path()
                tick.move(to: CGPoint(x: 20, y: y))
                tick.addLine(to: CGPoint(x: 24, y: y))
                ctx.stroke(tick, with: .color(.secondary), lineWidth: 0.5)
                ctx.draw(
                    Text(verbatim: String(page)).font(.system(size: 8)).foregroundColor(.secondary),
                    at: CGPoint(x: 10, y: y + 5)
                )
                y += pyStep
                page += step
            }
        }
        .frame(width: 24, height: height)
    }

    private func rulerStep(_ scale: CGFloat) -> Int {
        for s in [10, 20, 50, 100, 200, 500, 1000] {
            if CGFloat(s) * scale >= 45 { return s }
        }
        return 1000
    }
}

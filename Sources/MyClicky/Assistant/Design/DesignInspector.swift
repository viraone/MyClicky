import SwiftUI

struct DesignInspector: View {
    @ObservedObject var model: DesignEditorModel
    var extra: (DesignElement) -> AnyView = { _ in AnyView(EmptyView()) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if model.selected.isEmpty {
                    Text("Select something to edit it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    if let e = model.selectedElement {
                        extra(e)
                    }
                    arrange
                    if let e = model.selectedElement {
                        style(e)
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 240)
    }

    private var arrange: some View {
        DesignSection(title: "Arrange") {
            HStack(spacing: 4) {
                iconButton("square.3.layers.3d.top.filled", "Bring to Front") { model.bringToFront() }
                iconButton("arrow.up.square", "Bring Forward") { model.bringForward() }
                iconButton("arrow.down.square", "Send Backward") { model.sendBackward() }
                iconButton("square.3.layers.3d.bottom.filled", "Send to Back") { model.sendToBack() }
            }
            HStack(spacing: 4) {
                iconButton("align.horizontal.left", "Align Left") { model.align(.left) }
                iconButton("align.horizontal.center", "Align Center X") { model.align(.centerX) }
                iconButton("align.horizontal.right", "Align Right") { model.align(.right) }
                iconButton("align.vertical.top", "Align Top") { model.align(.top) }
                iconButton("align.vertical.center", "Align Center Y") { model.align(.centerY) }
                iconButton("align.vertical.bottom", "Align Bottom") { model.align(.bottom) }
            }
            if model.selected.count > 2 {
                HStack(spacing: 4) {
                    iconButton("distribute.horizontal.center", "Distribute Horizontally") { model.distribute(.horizontal) }
                    iconButton("distribute.vertical.center", "Distribute Vertically") { model.distribute(.vertical) }
                }
            }
            HStack(spacing: 4) {
                iconButton("arrow.left.and.right.righttriangle.left.righttriangle.right", "Flip Horizontal") { model.flipHorizontal() }
                iconButton("arrow.up.and.down.righttriangle.up.righttriangle.down", "Flip Vertical") { model.flipVertical() }
            }
            HStack(spacing: 4) {
                iconButton("square.on.square.dashed", "Group Selection") { model.groupSelection() }
                iconButton("square.on.square", "Ungroup Selection") { model.ungroupSelection() }
            }
            HStack(spacing: 4) {
                iconButton("lock", "Toggle Lock") { model.toggleLock() }
                iconButton("plus.square.on.square", "Duplicate Selection") { model.duplicateSelection() }
                iconButton("trash", "Delete Selection") { model.deleteSelection() }
            }
            HStack(spacing: 4) {
                iconButton("paintbrush", "Copy Style") { model.copyStyle() }
                iconButton("paintbrush.fill", "Paste Style") { model.pasteStyle() }
                    .disabled(!model.hasCopiedStyle)
            }
        }
    }

    private func iconButton(_ systemName: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .frame(width: 24, height: 22)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help(help)
    }

    @ViewBuilder
    private func style(_ e: DesignElement) -> some View {
        DesignSection(title: "Style") {
            fillControls(e)
            DesignColorRow(title: "Line color", color: model.binding(e.id, \.stroke, fallback: .black), brand: model.brand.colors)
            DesignSlider(title: "Line", value: model.binding(e.id, \.strokeWidth, fallback: 0), range: 0...40, model: model)
            if e.kind == .rectangle || e.kind == .image {
                DesignSlider(title: "Corners", value: model.binding(e.id, \.cornerRadius, fallback: 0), range: 0...200, model: model)
            }
            DesignSlider(title: "Rotate", value: model.binding(e.id, \.rotation, fallback: 0), range: 0...360, model: model)
            DesignSlider(title: "Opacity", value: model.binding(e.id, \.opacity, fallback: 1), range: 0.05...1, model: model)
            Toggle("Shadow", isOn: model.binding(e.id, \.shadow, fallback: false))
        }
    }

    @ViewBuilder
    private func fillControls(_ e: DesignElement) -> some View {
        switch e.kind {
        case .text, .image, .drawing, .line, .arrow:
            EmptyView()
        default:
            if case .solid(let c) = e.fill {
                DesignColorRow(title: "Fill", color: Binding(
                    get: { c },
                    set: { newColor in model.update(e.id) { $0.fill = .solid(newColor) } }
                ), brand: model.brand.colors)
            }
            if case .gradient(let a, let b, let angle) = e.fill {
                DesignColorRow(title: "From", color: Binding(
                    get: { a },
                    set: { newColor in model.update(e.id) { $0.fill = .gradient(newColor, b, angle: angle) } }
                ), brand: model.brand.colors)
                DesignColorRow(title: "To", color: Binding(
                    get: { b },
                    set: { newColor in model.update(e.id) { $0.fill = .gradient(a, newColor, angle: angle) } }
                ), brand: model.brand.colors)
                DesignSlider(title: "Angle", value: Binding(
                    get: { angle },
                    set: { newAngle in model.update(e.id) { $0.fill = .gradient(a, b, angle: newAngle) } }
                ), range: 0...360, model: model)
            }
            HStack(spacing: 4) {
                Button("Solid") {
                    model.update(e.id) { $0.fill = .solid(DesignColor(hex: "#4C6EF5")) }
                }
                Button("Gradient") {
                    model.update(e.id) { $0.fill = .gradient(DesignColor(hex: "#4C6EF5"), DesignColor(hex: "#F06595"), angle: 90) }
                }
                Button("No fill") {
                    model.update(e.id) { $0.fill = .none }
                }
            }
            .controlSize(.small)
        }
    }
}

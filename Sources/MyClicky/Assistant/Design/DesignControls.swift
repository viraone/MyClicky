import SwiftUI
import AppKit

extension Color {
    init(design c: DesignColor) {
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
    }
}

extension DesignColor {
    init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(
            r: Double(ns.redComponent),
            g: Double(ns.greenComponent),
            b: Double(ns.blueComponent),
            a: Double(ns.alphaComponent)
        )
    }
}

extension DesignEditorModel {
    func binding<T>(
        _ id: UUID,
        _ path: WritableKeyPath<DesignElement, T>,
        fallback: T
    ) -> Binding<T> {
        Binding(
            get: {
                self.page.elements.first { $0.id == id }?[keyPath: path] ?? fallback
            },
            set: { newValue in
                self.update(id) { $0[keyPath: path] = newValue }
            }
        )
    }
}

struct DesignColorRow: View {
    let title: String
    @Binding var color: DesignColor
    var brand: [DesignColor] = []

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Button {
                    NSColorSampler().show { picked in
                        if let picked {
                            color = DesignColor(color: Color(nsColor: picked))
                        }
                    }
                } label: {
                    Image(systemName: "eyedropper")
                }
                ColorPicker(
                    "",
                    selection: Binding(
                        get: { Color(design: color) },
                        set: { color = DesignColor(color: $0) }
                    ),
                    supportsOpacity: false
                )
                .labelsHidden()
            }
            if !brand.isEmpty {
                HStack {
                    ForEach(Array(brand.prefix(8).enumerated()), id: \.offset) { _, swatch in
                        Button {
                            color = swatch
                        } label: {
                            Circle()
                                .fill(Color(design: swatch))
                                .frame(width: 16, height: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct DesignSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var model: DesignEditorModel

    var body: some View {
        HStack {
            Text(title).font(.caption).frame(width: 70, alignment: .leading)
            Slider(
                value: $value,
                in: range,
                onEditingChanged: { editing in
                    editing ? model.beginGesture() : model.endGesture()
                }
            )
            .controlSize(.small)
        }
    }
}

struct DesignSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
            content
        }
    }
}

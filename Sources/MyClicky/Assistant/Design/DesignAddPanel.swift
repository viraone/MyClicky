import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DesignAddPanel: View {
    @ObservedObject var model: DesignEditorModel
    @State private var background = DesignColor.white
    @State private var second = DesignColor(hex: "#4C6EF5")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                textSection
                photosSection
                shapesSection
                extrasSection
                iconsSection
                collageSection
                templatesSection
                backgroundSection
            }
            .padding(10)
        }
        .frame(width: 176)
    }

    private var textSection: some View {
        DesignSection(title: "Text") {
            Button("Add heading") { model.addText("Heading", size: 110) }
                .controlSize(.small)
            Button("Add subheading") { model.addText("Subheading", size: 64) }
                .controlSize(.small)
            Button("Add text") { model.addText("Your text here", size: 36) }
                .controlSize(.small)
        }
    }

    private var photosSection: some View {
        DesignSection(title: "Photos") {
            Button("Open photo…") {
                let panel = NSOpenPanel()
                panel.level = .floating
                panel.allowedContentTypes = [.image]
                panel.allowsMultipleSelection = true
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK {
                    for url in panel.urls {
                        _ = model.addImage(url)
                    }
                }
            }
            .controlSize(.small)
        }
    }

    private var shapesSection: some View {
        DesignSection(title: "Shapes") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                shapeButton(.rectangle, "rectangle")
                shapeButton(.ellipse, "circle")
                shapeButton(.triangle, "triangle")
                shapeButton(.star, "star")
                shapeButton(.hexagon, "hexagon")
                shapeButton(.line, "line.diagonal")
                shapeButton(.arrow, "arrow.right")
            }
            Toggle(isOn: $model.drawingMode) {
                Text("Draw freehand")
            }
            .toggleStyle(.button)
            .controlSize(.small)
        }
    }

    private func shapeButton(_ kind: DesignElementKind, _ systemImage: String) -> some View {
        Button {
            model.addShape(kind)
        } label: {
            Image(systemName: systemImage)
        }
        .controlSize(.small)
    }

    private var extrasSection: some View {
        DesignSection(title: "Extras") {
            Button("QR code") { model.addWidget(.qr) }
                .controlSize(.small)
            Button("Chart") { model.addWidget(.chart) }
                .controlSize(.small)
            Button("Table") { model.addWidget(.table) }
                .controlSize(.small)
        }
    }

    private var iconsSection: some View {
        DesignSection(title: "Icons") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                ForEach(DesignIcon.allCases, id: \.self) { icon in
                    Button {
                        model.addWidget(.icon, icon: icon)
                    } label: {
                        Canvas { ctx, size in
                            ctx.fill(
                                Path(DesignRenderer.iconPath(icon, in: CGRect(origin: .zero, size: size))),
                                with: .color(.primary)
                            )
                        }
                        .frame(width: 20, height: 20)
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private var collageSection: some View {
        DesignSection(title: "Collage") {
            ForEach(DesignCollage.allCases) { c in
                Button(c.title) { model.applyCollage(c) }
                    .controlSize(.small)
            }
        }
    }

    private var templatesSection: some View {
        DesignSection(title: "Templates") {
            ForEach(DesignStarter.allCases) { s in
                Button(s.title) { model.applyStarter(s) }
                    .controlSize(.small)
            }
            ForEach(DesignStore.templates(root: model.root)) { info in
                Button(info.name) {
                    if let d = DesignStore.documentFromTemplate(info.id, root: model.root) {
                        model.replace(with: d)
                    }
                }
                .controlSize(.small)
            }
        }
    }

    private var backgroundSection: some View {
        DesignSection(title: "Background") {
            DesignColorRow(title: "Color", color: $background, brand: model.brand.colors)
                .onChange(of: background) { model.setBackground(.solid(background)) }
            DesignColorRow(title: "Blend to", color: $second, brand: model.brand.colors)
            Button("Gradient") { model.setBackground(.gradient(background, second, angle: 90)) }
                .controlSize(.small)
            Button("Transparent") { model.setBackground(DesignFill.none) }
                .controlSize(.small)
        }
    }
}

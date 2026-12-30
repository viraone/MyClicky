import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DesignBrandPanel: View {
    @ObservedObject var model: DesignEditorModel
    @State private var newColor = DesignColor(hex: "#E03131")

    private func save() {
        _ = DesignStore.saveBrand(model.brand, root: model.root)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            DesignSection(title: "Brand colors") {
                HStack {
                    ForEach(model.brand.colors.indices, id: \.self) { index in
                        Circle()
                            .fill(Color(design: model.brand.colors[index]))
                            .frame(width: 18, height: 18)
                            .onTapGesture {
                                model.brand.colors.remove(at: index)
                                save()
                            }
                            .help("Click to remove")
                    }
                }
                DesignColorRow(title: "New color", color: $newColor)
                Button("Add color") {
                    guard model.brand.colors.count < 8 else { return }
                    guard !model.brand.colors.contains(where: { $0.hex == newColor.hex }) else { return }
                    model.brand.colors.append(newColor)
                    save()
                }
            }

            DesignSection(title: "Brand font") {
                Picker("Font", selection: $model.brand.fontName) {
                    ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
                .onChange(of: model.brand.fontName) { save() }
                Button("Add font file…") {
                    NSApp.activate(ignoringOtherApps: true)
                    let panel = NSOpenPanel()
                    panel.level = .floating
                    panel.allowedContentTypes = [.font]
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        if let name = DesignStore.importFont(url, root: model.root) {
                            model.brand.fontName = name
                            save()
                        }
                    }
                }
            }

            DesignSection(title: "Logo") {
                Button("Choose logo…") {
                    NSApp.activate(ignoringOtherApps: true)
                    let panel = NSOpenPanel()
                    panel.level = .floating
                    panel.allowedContentTypes = [.image]
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        let folder = model.root.appendingPathComponent("brand")
                        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                        let ext = url.pathExtension
                        let dest = folder.appendingPathComponent("logo.\(ext)")
                        if FileManager.default.fileExists(atPath: dest.path) {
                            try? FileManager.default.removeItem(at: dest)
                        }
                        try? FileManager.default.copyItem(at: url, to: dest)
                        model.brand.logoFile = dest.lastPathComponent
                        save()
                    }
                }
                if let logo = model.brand.logoFile {
                    let folder = model.root.appendingPathComponent("brand")
                    Button("Put logo on page") {
                        _ = model.addImage(folder.appendingPathComponent(logo))
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 250)
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DesignTopBar: View {
    @ObservedObject var model: DesignEditorModel
    @Binding var zoom: Double
    var onClose: (() -> Void)? = nil

    @State private var transparent = false
    @State private var showBrand = false
    @State private var showSize = false
    @State private var w = 1080
    @State private var h = 1080

    var body: some View {
        HStack(spacing: 8) {
            if let onClose {
                Button(action: onClose) {
                    Label("Back to Capture", systemImage: "chevron.left")
                        .labelStyle(.titleAndIcon)
                        .fixedSize()
                }
                .buttonStyle(.borderedProminent)
                .help("Back to your screenshots (Esc). Your design is saved.")
            }
            newMenu
            openMenu
            nameField
            sizeButton
            historyButtons
            zoomControls
            toggles
            Spacer()
            brandButton
            exportMenu
            moreMenu
        }
        .controlSize(.small)
        .padding(.horizontal, 8)
    }

    private var newMenu: some View {
        Menu("New") {
            ForEach(Array(DesignSizePreset.allCases), id: \.self) { preset in
                Button("\(preset.title)  \(Int(preset.size.width))×\(Int(preset.size.height))") {
                    model.newDocument(preset)
                }
            }
        }
    }

    private var openMenu: some View {
        Menu("Open") {
            ForEach(DesignStore.list(root: model.root)) { info in
                Button(info.name) {
                    model.open(info.id)
                }
            }
            Divider()
            Button("Delete this design") {
                let old = model.document.id
                model.newDocument(.instagramPost)
                _ = DesignStore.delete(old, root: model.root)
            }
        }
    }

    private var nameField: some View {
        TextField("Name", text: Binding(
            get: { model.document.name },
            set: { newValue in model.change { $0.name = newValue } }
        ))
        .frame(width: 90)
    }

    private var sizeButton: some View {
        Button("Size") {
            w = Int(model.document.size.width)
            h = Int(model.document.size.height)
            showSize = true
        }
        .popover(isPresented: $showSize, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(DesignSizePreset.allCases), id: \.self) { preset in
                    Button("\(preset.title)  \(Int(preset.size.width))×\(Int(preset.size.height))") {
                        model.resize(width: Int(preset.size.width), height: Int(preset.size.height))
                    }
                }
                Divider()
                HStack {
                    TextField("W", value: $w, format: .number)
                        .frame(width: 60)
                    TextField("H", value: $h, format: .number)
                        .frame(width: 60)
                    Button("Apply") {
                        model.resize(width: w, height: h)
                    }
                }
                Divider()
                Button("Make square, portrait and story copies…") {
                    chooseFolderForEverySize()
                }
                .help("Copies of this design, laid out again for each size, saved as PNG too")
            }
            .padding()
            .preferredColorScheme(.dark)
        }
    }

    private var historyButtons: some View {
        HStack(spacing: 4) {
            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)

            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!model.canRedo)
        }
    }

    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button {
                zoom = max(0.25, zoom - 0.25)
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }

            Button("Fit") {
                zoom = 1
            }
            .fixedSize()

            Button {
                zoom = min(4, zoom + 0.25)
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }
        }
    }

    private var toggles: some View {
        HStack(spacing: 4) {
            Toggle(isOn: $model.showGrid) {
                Image(systemName: "grid")
            }
            .toggleStyle(.button)

            Toggle(isOn: $model.showRulers) {
                Image(systemName: "ruler")
            }
            .toggleStyle(.button)

            Toggle(isOn: $model.snapping) {
                Image(systemName: "dot.squareshape.split.2x2")
            }
            .toggleStyle(.button)
        }
    }

    private var brandButton: some View {
        Button("Brand") {
            showBrand = true
        }
        .popover(isPresented: $showBrand, arrowEdge: .bottom) {
            DesignBrandPanel(model: model)
                .preferredColorScheme(.dark)
        }
    }

    private var exportMenu: some View {
        Menu("Export") {
            Toggle("Transparent background", isOn: $transparent)
            Divider()
            ForEach(Array(DesignExportFormat.allCases), id: \.self) { format in
                Button(format.title) {
                    save(format)
                }
            }
            Button("Animated video (MP4)…") {
                saveVideo()
            }
            Divider()
            Button("Copy image") {
                copy()
            }
        }
    }

    private var moreMenu: some View {
        Menu("More") {
            Button("Save as template") {
                if DesignStore.saveTemplate(model.document, name: model.document.name, root: model.root) {
                    model.notice = "Saved to your templates."
                }
            }
            Button("Bulk create from list (CSV)…") {
                bulkCreate()
            }
        }
    }

    private func save(_ f: DesignExportFormat) {
        let panel = NSSavePanel()
        panel.level = .floating
        panel.nameFieldStringValue = "\(model.document.name).\(f.rawValue)"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            let ok = DesignExport.export(
                model.document,
                pageIndex: model.pageIndex,
                format: f,
                transparent: transparent,
                to: url,
                loader: model.loader
            )
            model.notice = ok ? "Saved \(url.lastPathComponent)." : "Couldn't save that file."
        }
    }

    private func copy() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("design-copy.png")
        _ = DesignExport.export(
            model.document,
            pageIndex: model.pageIndex,
            format: .png,
            transparent: transparent,
            to: url,
            loader: model.loader
        )
        if let image = NSImage(contentsOf: url) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
            model.notice = "Copied."
        }
    }

    private func chooseFolderForEverySize() {
        showSize = false
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.level = .floating
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save here"
        panel.message = "Choose where to put a picture of every size"
        if panel.runModal() == .OK, let url = panel.url {
            model.makeEverySize(exportingTo: url)
        }
    }

    private func bulkCreate() {
        let panel = NSOpenPanel()
        panel.level = .floating
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                let n = model.bulkCreate(csv: text)
                if n > 0 {
                    model.notice = "Made \(n) sets of pages."
                }
            }
        }
    }

    private func saveVideo() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.level = .floating
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "\(model.document.name).mp4"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let page = model.page
        let size = model.document.size
        var images: [String: CGImage] = [:]
        for element in page.elements where element.kind == .image {
            images[element.image.file] = model.loader(element.image.file)
        }
        let pictures = images
        model.notice = "Making the video…"
        Task {
            let saved = await Task.detached(priority: .userInitiated) {
                DesignVideoExport.export(page: page, size: size, to: url, loader: { pictures[$0] })
            }.value
            model.notice = saved ? "Saved the video." : "Couldn't save the video."
        }
    }
}

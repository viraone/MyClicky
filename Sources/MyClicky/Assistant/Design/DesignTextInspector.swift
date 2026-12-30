import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DesignTextInspector: View {
    @ObservedObject var model: DesignEditorModel
    let element: DesignElement
    @State private var busy = false
    @State private var language = "Spanish"
    @State private var topic = ""

    var body: some View {
        textSection
        aiSection
    }

    private var textSection: some View {
        DesignSection(title: "Text") {
            TextEditor(text: model.binding(element.id, \.text.string, fallback: ""))
                .frame(height: 70)
                .font(.body)
            fontPicker
            Button("Add font file…", action: addFont)
            DesignSlider(title: "Size", value: model.binding(element.id, \.text.size, fallback: 48), range: 8...400, model: model)
            boldItalicRow
            alignmentPicker
            listPicker
            DesignColorRow(title: "Color", color: model.binding(element.id, \.text.color, fallback: .black), brand: model.brand.colors)
            DesignSlider(title: "Spacing", value: model.binding(element.id, \.text.letterSpacing, fallback: 0), range: -5...40, model: model)
            DesignSlider(title: "Line height", value: model.binding(element.id, \.text.lineSpacing, fallback: 1), range: 0.6...3, model: model)
            DesignSlider(title: "Outline", value: model.binding(element.id, \.text.outlineWidth, fallback: 0), range: 0...20, model: model)
            DesignColorRow(title: "Outline", color: model.binding(element.id, \.text.outlineColor, fallback: .black), brand: model.brand.colors)
            DesignSlider(title: "Curve", value: model.binding(element.id, \.text.curve, fallback: 0), range: -180...180, model: model)
        }
    }

    private var fontPicker: some View {
        Picker("Font", selection: model.binding(element.id, \.text.fontName, fallback: "")) {
            ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { family in
                Text(family).tag(family)
            }
        }
    }

    private var boldItalicRow: some View {
        HStack {
            Toggle("B", isOn: model.binding(element.id, \.text.bold, fallback: false))
                .toggleStyle(.button)
            Toggle("I", isOn: model.binding(element.id, \.text.italic, fallback: false))
                .toggleStyle(.button)
        }
    }

    private var alignmentPicker: some View {
        Picker("", selection: model.binding(element.id, \.text.alignment, fallback: .left)) {
            Image(systemName: "text.alignleft").tag(DesignTextAlignment.left)
            Image(systemName: "text.aligncenter").tag(DesignTextAlignment.center)
            Image(systemName: "text.alignright").tag(DesignTextAlignment.right)
        }
        .pickerStyle(.segmented)
    }

    private var listPicker: some View {
        Picker("List", selection: model.binding(element.id, \.text.list, fallback: .none)) {
            Text("None").tag(DesignListStyle.none)
            Text("Bullets").tag(DesignListStyle.bullet)
            Text("Numbers").tag(DesignListStyle.numbered)
        }
    }

    private var aiSection: some View {
        DesignSection(title: "AI writing") {
            Group {
                HStack {
                    TextField("Write about…", text: $topic)
                    Button("Write") { write() }
                        .disabled(topic.isEmpty)
                }
                HStack {
                    Button("Improve") { run("Improve the wording") }
                    Button("Shorter") { run("Make it shorter") }
                }
                HStack {
                    Button("Longer") { run("Make it a little longer") }
                    Button("Fix spelling") { run("Fix spelling and grammar only") }
                }
                HStack {
                    TextField("Language", text: $language)
                    Button("Translate") { run("Translate into \(language)") }
                }
            }
            .disabled(busy)
            if busy {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func addFont() {
        let panel = NSOpenPanel()
        panel.level = .floating
        panel.allowedContentTypes = [UTType.font]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let family = DesignStore.importFont(url, root: model.root) else { return }
        model.update(element.id) { $0.text.fontName = family }
    }

    private func run(_ instruction: String) {
        let id = element.id
        let text = element.text.string
        busy = true
        Task { @MainActor in
            do {
                let new = try await DesignAI.transform(text, instruction: instruction)
                model.update(id) { $0.text.string = new }
            } catch {
                model.notice = error.localizedDescription
            }
            busy = false
        }
    }

    private func write() {
        let id = element.id
        busy = true
        Task { @MainActor in
            do {
                let new = try await DesignAI.transform(topic, instruction: "The text is a topic. Write one short, catchy line for a design about it")
                model.update(id) { $0.text.string = new }
            } catch {
                model.notice = error.localizedDescription
            }
            busy = false
        }
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DesignContentInspector: View {
    @ObservedObject var model: DesignEditorModel
    let element: DesignElement

    @State private var chartText = ""
    @State private var tableText = ""

    var body: some View {
        switch element.kind {
        case .image: imageSection
        case .chart: chartSection
        case .table: tableSection
        case .qr: qrSection
        case .icon: iconSection
        default: EmptyView()
        }
    }

    // MARK: - Image

    private var imageSection: some View {
        DesignSection(title: "Photo") {
            Button("Replace photo…") {
                let panel = NSOpenPanel()
                panel.level = .floating
                panel.allowedContentTypes = [.image]
                panel.allowsMultipleSelection = false
                panel.canChooseDirectories = false
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK, let url = panel.url {
                    if let file = DesignStore.importAsset(url, project: model.document.id, root: model.root) {
                        model.update(element.id) { $0.image.file = file }
                    } else {
                        model.notice = "Couldn't open that picture."
                    }
                }
            }
            DesignSlider(title: "Brightness", value: model.binding(element.id, \.image.brightness, fallback: 0), range: -0.5...0.5, model: model)
            DesignSlider(title: "Contrast", value: model.binding(element.id, \.image.contrast, fallback: 1), range: 0.5...1.8, model: model)
            DesignSlider(title: "Saturation", value: model.binding(element.id, \.image.saturation, fallback: 1), range: 0...2, model: model)
            DesignSlider(title: "Warmth", value: model.binding(element.id, \.image.warmth, fallback: 0), range: -1...1, model: model)
            DesignSlider(title: "Blur", value: model.binding(element.id, \.image.blur, fallback: 0), range: 0...30, model: model)
            Picker("Filter", selection: model.binding(element.id, \.image.filter, fallback: DesignFilter.none)) {
                ForEach(DesignFilter.allCases, id: \.self) { c in
                    Text(c.rawValue.capitalized).tag(c)
                }
            }
            Picker("Crop", selection: model.binding(element.id, \.image.crop, fallback: DesignCropShape.none)) {
                ForEach(DesignCropShape.allCases, id: \.self) { c in
                    Text(c.rawValue.capitalized).tag(c)
                }
            }
            Picker("Mockup", selection: model.binding(element.id, \.image.mockup, fallback: DesignMockup.none)) {
                ForEach(DesignMockup.allCases, id: \.self) { c in
                    Text(c.rawValue.capitalized).tag(c)
                }
            }
            Toggle("Remove background", isOn: model.binding(element.id, \.image.removeBackground, fallback: false))
        }
    }

    // MARK: - Chart

    private var chartSection: some View {
        DesignSection(title: "Chart") {
            Picker("Type", selection: model.binding(element.id, \.chart.type, fallback: DesignChartType.bar)) {
                ForEach(DesignChartType.allCases, id: \.self) { c in
                    Text(c.rawValue.capitalized).tag(c)
                }
            }
            TextEditor(text: $chartText)
                .font(.system(.caption, design: .monospaced))
                .frame(height: 90)
                .onAppear(perform: syncChartText)
                .onChange(of: element.id) { syncChartText() }
                .onChange(of: chartText) { applyChartText() }
            fillRow
        }
    }

    private func syncChartText() {
        let labels = element.chart.labels
        let values = element.chart.values
        chartText = zip(labels, values).map { label, value in
            "\(label), \(String(format: "%g", value))"
        }.joined(separator: "\n")
    }

    private func applyChartText() {
        let parsed = chartText.split(separator: "\n").map { line in
            guard let comma = line.lastIndex(of: ",") else {
                return (String(line).trimmingCharacters(in: .whitespaces), 0.0)
            }
            let label = String(line[..<comma]).trimmingCharacters(in: .whitespaces)
            let raw = String(line[line.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
            return (label, Double(raw) ?? 0)
        }
        model.update(element.id) {
            $0.chart.labels = parsed.map(\.0)
            $0.chart.values = parsed.map(\.1)
        }
    }

    // MARK: - Table

    private var tableSection: some View {
        DesignSection(title: "Table") {
            TextEditor(text: $tableText)
                .font(.system(.caption, design: .monospaced))
                .frame(height: 100)
                .onAppear(perform: syncTableText)
                .onChange(of: element.id) { syncTableText() }
                .onChange(of: tableText) { applyTableText() }
            Toggle("Header row", isOn: model.binding(element.id, \.table.headerRow, fallback: false))
        }
    }

    private func syncTableText() {
        tableText = element.table.rows
            .map { $0.joined(separator: ", ") }
            .joined(separator: "\n")
    }

    private func applyTableText() {
        let rows = tableText.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            line.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
        }
        model.update(element.id) { $0.table.rows = rows }
    }

    // MARK: - QR

    private var qrSection: some View {
        DesignSection(title: "QR code") {
            TextField("Link or text", text: model.binding(element.id, \.qrText, fallback: ""), axis: .vertical)
            fillRow
        }
    }

    // MARK: - Icon

    private var iconSection: some View {
        DesignSection(title: "Icon") {
            Picker("Icon", selection: model.binding(element.id, \.icon, fallback: DesignIcon.allCases.first ?? DesignIcon.allCases[0])) {
                ForEach(DesignIcon.allCases, id: \.self) { c in
                    Text(c.rawValue.capitalized).tag(c)
                }
            }
            fillRow
        }
    }

    // MARK: - Fill

    private var fillRow: some View {
        DesignColorRow(
            title: "Color",
            color: Binding(
                get: {
                    if case .solid(let c) = element.fill { return c }
                    return DesignColor(hex: "#4C6EF5")
                },
                set: { newValue in
                    model.update(element.id) { $0.fill = .solid(newValue) }
                }
            ),
            brand: model.brand.colors
        )
    }
}

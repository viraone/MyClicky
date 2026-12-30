import AppKit
import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers

/// The Flyer Maker tab: the poster is the hero on the left, with a slim
/// column of controls beside it and the save actions pinned underneath.
struct FlyerMakerView: View {
    @ObservedObject var model: FlyerMakerModel
    let accent: Color
    var onOpenInCapture: ((NSImage, URL) -> Void)?

    enum Section: String, CaseIterable { case comics = "Comics", details = "Show details" }
    @State private var section: Section = .comics
    @State private var dropTargeted = false

    var body: some View {
        GeometryReader { geo in
            if geo.size.width < 700 {
                VStack(spacing: 10) {
                    stage.frame(height: geo.size.height * 0.44)
                    inspector
                }
            } else {
                HStack(spacing: 14) {
                    stage
                    inspector.frame(width: min(440, max(340, geo.size.width * 0.34)))
                }
            }
        }
        .padding(.bottom, 4)
        .environment(\.colorScheme, .dark)
        .overlay { if dropTargeted { dropOverlay } }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: handleDrop)
        // A status message is read once; clear it after a few seconds.
        .task(id: model.notice) {
            guard model.notice != nil else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { model.notice = nil }
        }
    }

    // MARK: - Preview

    private var stage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.32))
            RadialGradient(colors: [accent.opacity(0.16), .clear], center: .center,
                           startRadius: 10, endRadius: 460)
            if let preview = model.preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(1080.0 / 1350.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
                    .padding(18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .top) {
            if !model.busy.isEmpty {
                pill {
                    ProgressView().controlSize(.small)
                    Text("Cutting out the photo…")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let message = model.notice {
                pill {
                    Image(systemName: "info.circle.fill").foregroundStyle(accent)
                    Text(message)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.notice)
    }

    private func pill<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 7, content: content)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color(white: 0.12).opacity(0.95)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .padding(12)
    }

    private var dropOverlay: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(accent, style: StrokeStyle(lineWidth: 2.5, dash: [9, 6]))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accent.opacity(0.14)))
            .overlay {
                Label("Drop photos to add them", systemImage: "photo.badge.plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .allowsHitTesting(false)
    }

    // MARK: - Controls

    private var inspector: some View {
        VStack(spacing: 10) {
            sectionPicker
            ScrollView(.vertical, showsIndicators: false) {
                switch section {
                case .comics: FlyerComicList(model: model, accent: accent, onAddPhotos: addPhotos)
                case .details: FlyerMakerForm(model: model, accent: accent)
                }
            }
            actionBar
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 3) {
            ForEach(Section.allCases, id: \.self) { item in
                Button { section = item } label: {
                    HStack(spacing: 6) {
                        Text(item.rawValue)
                        if item == .comics {
                            Text("\(model.comics.count)")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                        }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(section == item ? 0.95 : 0.5))
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(section == item ? 0.12 : 0)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private var actionBar: some View {
        VStack(spacing: 7) {
            if model.hasUnsavedChanges {
                saveButton
            } else {
                savedCard
            }
            HStack(spacing: 7) {
                secondaryButton("Copy image", icon: "doc.on.doc", action: copyPNG)
                secondaryButton("Mark up", icon: "pencil.tip.crop.circle", action: openInCapture)
                    .help("Open the flyer in Peeky Capture")
            }
        }
        .disabled(model.comics.isEmpty)
        .opacity(model.comics.isEmpty ? 0.45 : 1)
    }

    private var saveButton: some View {
        VStack(spacing: 6) {
            if model.savedMark != nil {
                Label("You have unsaved changes", systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }
            Button(action: savePNG) {
                Label(model.savedMark == nil ? "Save flyer" : "Save changes",
                      systemImage: "square.and.arrow.down")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black.opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(LinearGradient(colors: [accent, accent.opacity(0.72)],
                                             startPoint: .top, endPoint: .bottom)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Save a 1080 × 1350 PNG, ready for Instagram")
        }
    }

    private var savedCard: some View {
        VStack(spacing: 6) {
            Label("Saved. No changes since.", systemImage: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.green)
            Text(model.savedFileURL?.lastPathComponent ?? "")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .truncationMode(.middle)
            HStack(spacing: 7) {
                secondaryButton("Show in Finder", icon: "folder") {
                    if let url = model.savedFileURL {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
                secondaryButton("Save again", icon: "square.and.arrow.down", action: savePNG)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color.green.opacity(0.1)))
    }

    private func secondaryButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true else { return }
                Task { @MainActor in
                    model.addComic(photoURL: url)
                    section = .comics
                }
            }
        }
        return true
    }

    private var suggestedFileName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "peeky-flyer-\(formatter.string(from: model.show.date)).png"
    }

    private func addPhotos() {
        guard model.comics.count < FlyerMakerModel.maxComics else {
            model.notice = "A flyer can have up to 8 comics."
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image]
        panel.message = "Choose the comic photos"
        panel.prompt = "Add"
        panel.level = .floating
        panel.beginForPeeky { response in
            guard response == .OK else { return }
            let urls = panel.urls
            Task { @MainActor in
                for url in urls { model.addComic(photoURL: url) }
            }
        }
    }

    private func savePNG() {
        guard let image = model.fullSizeImage() else {
            model.notice = "Couldn't render the flyer."
            return
        }
        let document = model.document
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = suggestedFileName
        if let last = model.savedFileURL {
            panel.directoryURL = last.deletingLastPathComponent()
            panel.nameFieldStringValue = last.lastPathComponent
        }
        panel.canCreateDirectories = true
        panel.prompt = "Save"
        panel.level = .floating
        panel.beginForPeeky { response in
            guard response == .OK, let url = panel.url else { return }
            let ok = FlyerRenderer.writePNG(image, to: url)
            Task { @MainActor in
                if ok { model.markSaved(document, to: url) }
                model.notice = ok ? "Saved \(url.lastPathComponent)" : "Couldn't save the PNG."
            }
        }
    }

    private func copyPNG() {
        guard let data = model.exportPNGData() else {
            model.notice = "Couldn't render the flyer."
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
        model.notice = "Flyer copied. Paste it anywhere."
    }

    private func openInCapture() {
        guard let (image, url) = model.captureExport() else {
            model.notice = "Couldn't render the flyer."
            return
        }
        onOpenInCapture?(image, url)
    }
}

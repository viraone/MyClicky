import AppKit
import SwiftUI

struct CaptureHistoryView: View {
    let entries: [CaptureHistoryEntry]
    @Binding var search: String
    let onOpen: (CaptureHistoryEntry) -> Void
    let onDelete: (CaptureHistoryEntry) -> Void
    let onClear: () -> Void
    let onClose: () -> Void

    @State private var confirmingClear = false
    @State private var clearResetTask: Task<Void, Never>?

    var body: some View {
        let filtered = CaptureHistoryStore.filter(entries, query: search)

        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white.opacity(0.5))
                        .font(.system(size: 12))
                    TextField("Search captures by name or text…", text: $search)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color.white.opacity(0.08))
                )

                if !entries.isEmpty {
                    Button(action: {
                        if !confirmingClear {
                            confirmingClear = true
                            clearResetTask?.cancel()
                            clearResetTask = Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 4_000_000_000)
                                guard !Task.isCancelled else { return }
                                confirmingClear = false
                            }
                        } else {
                            clearResetTask?.cancel()
                            clearResetTask = nil
                            confirmingClear = false
                            onClear()
                        }
                    }) {
                        Text(confirmingClear ? "Really clear?" : "Clear")
                            .font(.system(size: 12))
                            .foregroundColor(confirmingClear ? .red : .white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }

                Button(action: {
                    clearResetTask?.cancel()
                    confirmingClear = false
                    onClose()
                }) {
                    Text("Done")
                        .font(.system(size: 12))
                        .foregroundColor(.cyan)
                }
                .buttonStyle(.plain)
            }

            if filtered.isEmpty {
                VStack {
                    Spacer()
                    Text(entries.isEmpty ? "No saved captures yet." : "No captures match \"\(search)\".")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.white.opacity(0.4))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filtered) { entry in
                            CaptureHistoryRow(
                                entry: entry,
                                onOpen: onOpen,
                                onDelete: onDelete
                            )
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.9))
        .onDisappear {
            clearResetTask?.cancel()
            confirmingClear = false
        }
        .onChange(of: entries.isEmpty) { isEmpty in
            if isEmpty {
                clearResetTask?.cancel()
                confirmingClear = false
            }
        }
    }
}

private struct CaptureHistoryRow: View {
    let entry: CaptureHistoryEntry
    let onOpen: (CaptureHistoryEntry) -> Void
    let onDelete: (CaptureHistoryEntry) -> Void

    var body: some View {
        HStack(spacing: 10) {
            thumbnailView
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.05))
                .cornerRadius(6)
                .clipped()

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.fileName)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)

                if !entry.ocrText.isEmpty {
                    Text(entry.ocrText.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(2)
                }

                HStack(spacing: 4) {
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.4))

                    if !FileManager.default.fileExists(atPath: entry.filePath) {
                        Text("· Missing")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.4))
                    }
                }
            }

            Spacer()

            Button(action: { onDelete(entry) }) {
                Image(systemName: "xmark")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.4))
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(Color.white.opacity(0.03))
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen(entry)
        }
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if FileManager.default.fileExists(atPath: entry.filePath) {
            if entry.attachmentKind == .file {
                Image(nsImage: NSWorkspace.shared.icon(forFile: entry.filePath))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                if let image = NSImage(contentsOfFile: entry.filePath) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "photo")
                        .foregroundColor(.white.opacity(0.3))
                }
            }
        } else {
            Image(systemName: "photo")
                .foregroundColor(.white.opacity(0.3))
        }
    }
}

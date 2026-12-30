import SwiftUI
import AppKit

struct DesignPagesBar: View {
    @ObservedObject var model: DesignEditorModel

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(model.document.pages.enumerated()), id: \.element.id) { i, page in
                        thumbnailButton(for: page, at: i)
                    }
                }
                .padding(.horizontal, 4)
            }
            Button { model.addPage() } label: {
                Image(systemName: "plus")
            }
            Button { model.duplicatePage() } label: {
                Image(systemName: "plus.square.on.square")
            }
            Button { model.deletePage() } label: {
                Image(systemName: "trash")
            }
            .disabled(model.document.pages.count == 1)
        }
        .frame(height: 56)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func thumbnailButton(for page: DesignPage, at i: Int) -> some View {
        let dim = max(model.document.size.width, model.document.size.height)
        let scale = dim > 0 ? 44.0 / dim : 1.0
        let cg = DesignRenderer.render(
            page: page,
            size: model.document.size,
            scale: scale * 2,
            loader: model.loader
        )
        Button { model.goToPage(i) } label: {
            ZStack(alignment: .bottomTrailing) {
                if let cg {
                    Image(decorative: cg, scale: 2)
                        .resizable()
                        .interpolation(.high)
                        .frame(
                            width: model.document.size.width * scale,
                            height: model.document.size.height * scale
                        )
                } else {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(width: 44, height: 44)
                }
                Text("\(i + 1)")
                    .font(.system(size: 8))
                    .padding(1)
            }
        }
        .buttonStyle(.plain)
        .overlay(
            Rectangle()
                .stroke(i == model.pageIndex ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }
}

struct DesignKeys: ViewModifier {
    let model: DesignEditorModel
    var onExit: (() -> Void)? = nil
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear { install() }
            .onDisappear { remove() }
    }

    private func install() {
        remove()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                handle(event) ? nil : event
            }
        }
    }

    private func remove() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }

    @MainActor
    private func handle(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .shift, .option, .control])

        if event.keyCode == 53, event.window is KeyablePanel, !mods.contains(.command), !mods.contains(.option), !mods.contains(.control) {
            if NSApp.keyWindow?.firstResponder is NSText {
                NSApp.keyWindow?.makeFirstResponder(nil)
                return true
            }
            if model.drawingMode || !model.selection.isEmpty {
                model.drawingMode = false
                model.selection = []
                return true
            }
            if let onExit {
                onExit()
                return true
            }
            return false
        }

        if NSApp.keyWindow?.firstResponder is NSText { return false }
        let key = event.charactersIgnoringModifiers?.lowercased()

        if mods == .command {
            switch key {
            case "z": model.undo(); return true
            case "c": model.copySelection(); return true
            case "v": model.pasteClipboard(); return true
            case "d": model.duplicateSelection(); return true
            case "a": model.selectAll(); return true
            case "g": model.groupSelection(); return true
            default: break
            }
        }
        if mods == [.command, .shift] {
            switch key {
            case "z": model.redo(); return true
            case "g": model.ungroupSelection(); return true
            default: break
            }
        }
        if !mods.contains(.command) && !mods.contains(.option) && !mods.contains(.control) {
            if !model.selection.isEmpty {
                switch event.keyCode {
                case 51, 117:
                    model.deleteSelection()
                    return true
                case 123:
                    model.nudge(dx: mods.contains(.shift) ? -10 : -1, dy: 0)
                    return true
                case 124:
                    model.nudge(dx: mods.contains(.shift) ? 10 : 1, dy: 0)
                    return true
                case 125:
                    model.nudge(dx: 0, dy: mods.contains(.shift) ? 10 : 1)
                    return true
                case 126:
                    model.nudge(dx: 0, dy: mods.contains(.shift) ? -10 : -1)
                    return true
                default: break
                }
            }
        }
        return false
    }
}

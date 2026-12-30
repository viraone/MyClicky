import SwiftUI

struct DesignView: View {
    @ObservedObject var model: DesignEditorModel = .shared
    var onClose: (() -> Void)? = nil
    var onAppear: () -> Void = {}
    var onDisappear: () -> Void = {}
    @State private var zoom = 1.0
    @AppStorage("designChatOpen") private var chatOpen = true
    @AppStorage("designChatWidth") private var chatWidth = DesignChatWidth.normal
    @State private var dragStart: Double?
    @ObservedObject var chat: DesignChatModel = .shared

    var body: some View {
        VStack(spacing: 0) {
            DesignTopBar(model: model, zoom: $zoom, onClose: onClose)
                .padding(.vertical, 6)
            Divider()
            GeometryReader { geo in
                let width = DesignChatWidth.clamp(chatWidth, total: geo.size.width)
                let remaining = geo.size.width - (chatOpen ? width : 0)
                HStack(spacing: 0) {
                    if !(chatOpen && remaining < 400) {
                        DesignAddPanel(model: model)
                        Divider()
                    }
                    VStack(spacing: 0) {
                        DesignCanvasView(model: model, zoom: zoom)
                        Divider()
                        DesignPagesBar(model: model)
                    }
                    .overlay(alignment: .topTrailing) {
                        if !chatOpen {
                            Button { chatOpen = true } label: {
                                Label("AI Chat", systemImage: "sparkles")
                            }
                            .buttonStyle(.borderedProminent)
                            .help("Ask AI to change this design")
                            .padding(.top, 26)
                            .padding(.trailing, 8)
                        }
                    }
                    if !(chatOpen && remaining < 800) {
                        Divider()
                        DesignInspector(model: model) { e -> AnyView in
                            AnyView(
                                Group {
                                    if e.kind == .text {
                                        DesignTextInspector(model: model, element: e)
                                    } else {
                                        DesignContentInspector(model: model, element: e)
                                    }
                                }
                                .id(e.id)
                            )
                        }
                    }
                    if chatOpen {
                        DesignChatSash(
                            onDrag: { resizeChat($0, total: geo.size.width) },
                            onReset: { chatWidth = DesignChatWidth.normal }
                        )
                        DesignChatPanel(
                            model: model, chat: chat, width: width,
                            isWide: width > DesignChatWidth.normal,
                            onToggleWide: { chatWidth = DesignChatWidth.toggled(width, total: geo.size.width) }
                        ) {
                            chatOpen = false
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                Text(notice)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 64)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(3))
                        if !Task.isCancelled {
                            model.notice = nil
                        }
                    }
            }
        }
        // Peeky's panel is dark whatever the Mac's appearance (same as Flyer Maker).
        .environment(\.colorScheme, .dark)
        .modifier(DesignKeys(model: model, onExit: onClose))
        // Picking a layer takes the keyboard back from the chat box, so Delete and the arrows reach it.
        .onChange(of: model.selection) { NSApp.keyWindow?.makeFirstResponder(nil) }
        .onAppear { onAppear() }
        .onDisappear {
            model.saveNow()
            onDisappear()
        }
    }

    /// Like VS Code: drag to widen, and dragging far past the smallest size closes the panel.
    private func resizeChat(_ delta: CGFloat?, total: Double) {
        guard let delta else {
            dragStart = nil
            return
        }
        let start = dragStart ?? DesignChatWidth.clamp(chatWidth, total: total)
        dragStart = start
        let wanted = start + Double(delta)
        if DesignChatWidth.closes(wanted) {
            chatWidth = start // it comes back at the size it had
            dragStart = nil
            chatOpen = false
        } else {
            chatWidth = DesignChatWidth.clamp(wanted, total: total)
        }
    }
}

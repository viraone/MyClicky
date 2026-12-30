import SwiftUI

struct DesignView: View {
    @ObservedObject var model: DesignEditorModel = .shared
    var onClose: (() -> Void)? = nil
    var onAppear: () -> Void = {}
    var onDisappear: () -> Void = {}
    @State private var zoom = 1.0
    @AppStorage("designChatOpen") private var chatOpen = true
    @ObservedObject var chat: DesignChatModel = .shared

    var body: some View {
        VStack(spacing: 0) {
            DesignTopBar(model: model, zoom: $zoom, onClose: onClose)
                .padding(.vertical, 6)
            Divider()
            GeometryReader { geo in
                let narrow = geo.size.width < 1100
                HStack(spacing: 0) {
                    if !(chatOpen && geo.size.width < 700) {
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
                    if !(chatOpen && narrow) {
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
                        Divider()
                        DesignChatPanel(model: model, chat: chat) {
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
}

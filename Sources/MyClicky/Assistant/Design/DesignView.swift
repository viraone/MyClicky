import SwiftUI

struct DesignView: View {
    @ObservedObject var model: DesignEditorModel = .shared
    var onClose: (() -> Void)? = nil
    var onAppear: () -> Void = {}
    var onDisappear: () -> Void = {}
    @State private var zoom = 1.0

    var body: some View {
        VStack(spacing: 0) {
            DesignTopBar(model: model, zoom: $zoom, onClose: onClose)
                .padding(.vertical, 6)
            Divider()
            HStack(spacing: 0) {
                DesignAddPanel(model: model)
                Divider()
                VStack(spacing: 0) {
                    DesignCanvasView(model: model, zoom: zoom)
                    Divider()
                    DesignPagesBar(model: model)
                }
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
        .onAppear { onAppear() }
        .onDisappear {
            model.saveNow()
            onDisappear()
        }
    }
}

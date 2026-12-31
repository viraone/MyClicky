import AppKit
import SwiftUI

/// The floating "Stop" button shown while a guide records. Our own windows are left out of the
/// pictures, and clicks on it are not recorded (the click monitor only sees other apps).
@MainActor
final class ShowAndTellStopPanel {
    private(set) var panel: NSPanel?

    func show(recorder: ShowAndTellRecorder) {
        hide()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.contentView = FirstClickHostingView(
            rootView: ShowAndTellStopButton(recorder: recorder)
        )
        if let screen = NSScreen.main {
            panel.setFrameOrigin(
                NSPoint(
                    x: screen.visibleFrame.midX - 110,
                    y: screen.visibleFrame.minY + 24
                )
            )
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct ShowAndTellStopButton: View {
    @ObservedObject var recorder: ShowAndTellRecorder
    var body: some View {
        Button {
            recorder.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "stop.circle.fill")
                Text("Stop guide (\(recorder.count))")
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 220, height: 44)
            .background(Capsule().fill(Color.red))
        }
        .buttonStyle(.plain)
    }
}

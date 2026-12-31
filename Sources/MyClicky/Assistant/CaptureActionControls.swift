import AppKit
import SwiftUI

/// Compact row of pill buttons that kick off the different capture modes and
/// toggle the capture-history list. Lives at the top of the Capture tab.
struct CaptureModeBar: View {
    @ObservedObject var state: AssistantState
    @ObservedObject private var guide = ShowAndTellRecorder.shared

    var body: some View {
        HStack(spacing: 6) {
            pill("Region", symbol: "viewfinder") {
                state.onTriggerRegionCapture?()
            }
            pill("Window", symbol: "macwindow") {
                state.onTriggerWindowCapture?()
            }
            pill("3s", symbol: "timer") {
                state.onTriggerTimedCapture?(3)
            }
            pill("5s", symbol: "timer") {
                state.onTriggerTimedCapture?(5)
            }
            pill(guide.recording ? "Stop guide (\(guide.count))" : "Guide", symbol: guide.recording ? "stop.circle.fill" : "list.number", filled: guide.recording) {
                guide.toggle()
            }
            .fixedSize()
            .help(guide.note ?? "Show and tell: click through something while you talk, get a step-by-step guide")
            if state.designPaused {
                pill("Back to your design", symbol: "paintpalette", filled: true) {
                    state.showingCaptureHistory = false
                    state.designing = true
                }
                .fixedSize()
                .help("Your design is saved. Click to carry on with it.")
            } else {
                pill("Design", symbol: "paintpalette") {
                    state.showingCaptureHistory = false
                    state.designing = true
                }
            }
            Spacer(minLength: 4)
            pill(historyLabel, symbol: "clock.arrow.circlepath", highlighted: state.showingCaptureHistory) {
                state.showingCaptureHistory.toggle()
            }
        }
    }

    private var historyLabel: String {
        state.captureHistory.isEmpty ? "History" : "History (\(state.captureHistory.count))"
    }

    private func pill(_ title: String, symbol: String, highlighted: Bool = false, filled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
            }
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(filled ? Color.white : (highlighted ? Color.cyan : Color.white.opacity(0.85)))
            .padding(.horizontal, 8)
            .frame(minHeight: 26)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(filled ? Color.accentColor : Color.white.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }
}

/// Compact row of pill buttons that act on the current capture preview:
/// copy its text, ask Peeky about it, paste it to Claude, or drag the image
/// out. Wrapped in a horizontal scroll view so nothing truncates at half
/// width.
struct CapturePreviewActionBar: View {
    @ObservedObject var state: AssistantState

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                pill(state.captureOCRBusy ? "Reading…" : "Copy Text", symbol: "doc.text.viewfinder", disabled: state.captureOCRBusy) {
                    state.onCopyCaptureText?()
                }
                pill("Ask Peeky", symbol: "bubble.left.and.text.bubble.right") {
                    state.onAskAboutCapture?()
                }
                pill("Paste to Claude", symbol: "paperplane") {
                    state.onPasteCaptureToClaude?()
                }
                Spacer(minLength: 4)
                Label("Drag image out", systemImage: "hand.draw")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.horizontal, 8)
                    .frame(minHeight: 26)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
                    .onDrag {
                        CaptureDragProvider.itemProvider(
                            image: state.imageForClipboard,
                            url: state.captureURL,
                            preferImagePixels: state.editedCaptureImage != nil && state.clipboardChoice == .original,
                            attachmentKind: state.attachmentKind
                        )
                    }
            }
        }
    }

    private func pill(_ title: String, symbol: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
            }
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(.white.opacity(disabled ? 0.4 : 0.85))
            .padding(.horizontal, 8)
            .frame(minHeight: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

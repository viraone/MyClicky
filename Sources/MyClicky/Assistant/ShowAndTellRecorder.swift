import AppKit
import Foundation

/// "Show and tell": while on, each click in another app is pictured and what is said is kept,
/// then written out as a step-by-step guide. Keystrokes are never recorded.
@MainActor
final class ShowAndTellRecorder: ObservableObject {
    static let shared = ShowAndTellRecorder()
    static let maxSteps = 60

    @Published private(set) var recording = false
    @Published private(set) var count = 0
    @Published private(set) var note: String?

    private let capture = ScreenCaptureService()
    private let stopPanel = ShowAndTellStopPanel()
    private var speech: SpeechService?
    private var monitor: Any?
    private var heard = ""
    private var steps: [ShowAndTellStep] = []
    private var pending: Task<Void, Never>?
    private var starting = false

    /// Converts a screen-space location (bottom-left origin) to a normalised
    /// top-left-origin coordinate clamped to 0...1.
    static func normalized(_ location: CGPoint, in frame: CGRect) -> CGPoint {
        let x = (location.x - frame.minX) / frame.width
        let y = 1 - (location.y - frame.minY) / frame.height
        return CGPoint(
            x: min(max(x, 0), 1),
            y: min(max(y, 0), 1)
        )
    }

    static func folderName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return "Guide " + formatter.string(from: date)
    }

    func toggle() {
        Task {
            if recording {
                await stop()
            } else {
                await start()
            }
        }
    }

    func start() async {
        guard !recording, !starting else { return }
        starting = true
        defer { starting = false }

        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            note = "Allow screen recording in System Settings, then try again."
            return
        }

        steps = []
        count = 0
        heard = ""

        if await SpeechService.requestPermissions() {
            let s = SpeechService()
            s.onPartial = { [weak self] in self?.heard = $0 }
            if (try? s.start()) != nil {
                speech = s
            }
        }

        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                self?.clicked(at: location)
            }
        }

        recording = true
        stopPanel.show(recorder: self)
        note = speech == nil
            ? "Recording clicks (no microphone)."
            : "Recording. Click through it and say what you do."
    }

    private func clicked(at location: CGPoint) {
        guard recording, steps.count < Self.maxSteps else { return }
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(location, $0.frame, false) }) ?? NSScreen.main else { return }
        let said = heard
        let point = Self.normalized(location, in: screen.frame)
        let previous = pending
        pending = Task {
            await previous?.value
            guard let png = try? await capture.captureDisplayPNG(screen: screen) else {
                note = "Couldn't take a picture of that click."
                return
            }
            steps.append(ShowAndTellStep(png: png, point: point, heard: said))
            count = steps.count
        }
    }

    func stop() async {
        guard recording else { return }
        recording = false
        stopPanel.hide()
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        await pending?.value
        let final = await speech?.finish() ?? ""
        speech = nil

        guard !steps.isEmpty else {
            note = "No clicks were recorded."
            return
        }

        let folder = FileManager.default
            .urls(for: .picturesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Peeky Guides")
            .appendingPathComponent(Self.folderName(for: Date()))

        do {
            let url = try ShowAndTellGuide.write(
                steps: steps,
                final: final,
                to: folder,
                title: "Step-by-step guide"
            )
            NSWorkspace.shared.open(url)
            note = "Saved \(steps.count) steps in Pictures > Peeky Guides."
        } catch {
            note = "Couldn't save the guide: \(error.localizedDescription)"
        }

        steps = []
        count = 0
    }
}

import AppKit

@MainActor
final class CaptureController {
    private let hotkey = HotkeyMonitor()
    private let capture = ScreenCaptureService()
    private let selection = SelectionOverlayController()
    private let preview = CapturePreviewPanel()
    private let windowOverlay = WindowCaptureOverlayController()
    private let countdownOverlay = CaptureCountdownOverlayController()
    private var busy = false
    /// When set, captures are previewed in the assistant panel's Capture +
    /// Dictate tab instead of the floating thumbnail.
    var onCaptured: ((NSImage, URL) -> Void)?
    var onCaptureCancelled: (() -> Void)?

    func start() {
        hotkey.onTrigger = { [weak self] in self?.beginCapture() }
        hotkey.start()
    }

    /// Toggles the drag-to-select capture: starts it, or cancels an in-progress
    /// selection (used by the iOS remote's "5" key).
    func trigger() {
        if selection.isActive {
            selection.cancel()
        } else {
            // A stale `busy` (e.g. a save that never returned) must not block
            // new captures forever.
            busy = false
            beginCapture()
        }
    }

    private func beginCapture() {
        guard !busy else { return }
        let cursor = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(cursor, $0.frame, false) }) ?? NSScreen.main else {
            return
        }
        busy = true
        selection.begin(on: screen) { [weak self] rect in
            guard let self else { return }
            guard let rect else {
                self.busy = false
                return
            }
            Task {
                try? await self.captureAndSave(rect: rect, screen: screen)
                self.busy = false
            }
        }
    }

    private func captureAndSave(rect: CGRect, screen: NSScreen) async throws {
        let data = try await capture.captureCropped(rect: rect, screen: screen)
        try saveCapturedData(data, screen: screen, action: "capture")
    }

    private func saveCapturedData(_ data: Data, screen: NSScreen, action: String) throws {
        let url = try Self.destinationURL()
        try data.write(to: url)
        ActivityLog.recordAction(action, ["file": url.lastPathComponent])
        if let image = NSImage(data: data) {
            if let onCaptured {
                // The assistant owns the clipboard (it pairs the image with dictation).
                onCaptured(image, url)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([image])
                preview.show(image: image, fileURL: url, on: screen)
            }
        }
    }

    private static func destinationURL() throws -> URL {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop/VIRADETH_RESUME", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let usedNumbers = existing.compactMap { name -> Int? in
            guard name.hasPrefix("qw"), name.hasSuffix(".png") else { return nil }
            return Int(name.dropFirst(2).dropLast(4))
        }
        let nextNumber = (usedNumbers.max() ?? 0) + 1
        return folder.appendingPathComponent("qw\(nextNumber).png")
    }

    func triggerWindowCapture() {
        if windowOverlay.isActive {
            windowOverlay.cancel()
            busy = false
            return
        }

        if selection.isActive {
            selection.cancel()
        }
        if countdownOverlay.isActive {
            countdownOverlay.cancel()
        }

        busy = true
        let primaryScreenHeight = NSScreen.screens.first?.frame.height ?? 0

        Task {
            do {
                let candidates = try await capture.listCapturableWindows(primaryScreenHeight: primaryScreenHeight)
                windowOverlay.begin(candidates: candidates) { [weak self] picked in
                    guard let self else { return }
                    guard let picked else {
                        self.busy = false
                        self.onCaptureCancelled?()
                        return
                    }

                    let center = CGPoint(x: picked.frame.midX, y: picked.frame.midY)
                    let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main
                    guard let screen else {
                        self.busy = false
                        return
                    }

                    Task {
                        do {
                            let data = try await self.capture.captureWindow(id: picked.id, scale: screen.backingScaleFactor)
                            try self.saveCapturedData(data, screen: screen, action: "capture-window")
                        } catch {
                            // Log error or handle silently
                        }
                        self.busy = false
                    }
                }
            } catch {
                self.busy = false
            }
        }
    }

    func triggerTimedCapture(seconds: Int = 3) {
        if countdownOverlay.isActive {
            countdownOverlay.cancel()
            busy = false
            return
        }

        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(cursor, $0.frame, false) }) ?? NSScreen.main
        guard let screen else { return }

        busy = true
        countdownOverlay.begin(seconds: seconds, on: screen) { [weak self] completed in
            guard let self else { return }
            if !completed {
                self.busy = false
                self.onCaptureCancelled?()
                return
            }

            Task {
                let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? screen
                do {
                    let data = try await self.capture.captureDisplayPNG(screen: targetScreen, excludingOwnWindows: true)
                    try self.saveCapturedData(data, screen: targetScreen, action: "capture-timed")
                } catch {
                    // Log error or handle silently
                }
                self.busy = false
            }
        }
    }
}

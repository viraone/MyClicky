import AppKit
import SwiftUI

@MainActor
final class WindowCaptureOverlayController {
    private var windows: [NSWindow] = []
    private var monitor: Any?
    private var completion: ((CaptureWindowCandidate?) -> Void)?
    var hovered: CaptureWindowCandidate?
    private var candidates: [CaptureWindowCandidate] = []
    private var cursorPushed = false

    var isActive: Bool {
        !windows.isEmpty
    }

    func begin(candidates: [CaptureWindowCandidate], completion: @escaping (CaptureWindowCandidate?) -> Void) {
        cancel()
        self.completion = completion
        self.candidates = candidates

        if candidates.isEmpty {
            self.completion?(nil)
            self.completion = nil
            return
        }

        for screen in NSScreen.screens {
            let window = KeyableWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.level = .screenSaver
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.acceptsMouseMovedEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let view = WindowOverlayView()
            view.overlayController = self
            view.screen = screen
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }

        NSCursor.crosshair.push()
        cursorPushed = true

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            switch event.type {
            case .mouseMoved:
                let location = NSEvent.mouseLocation
                self.hovered = ScreenCaptureService.topmostWindow(at: location, in: self.candidates)
                self.redrawAll()
                return event
            case .leftMouseDown:
                let picked = self.hovered
                self.finish()
                self.completion?(picked)
                self.completion = nil
                return nil
            case .rightMouseDown:
                self.cancel()
                return nil
            case .keyDown:
                if event.keyCode == 53 {
                    self.cancel()
                    return nil
                }
                return event
            default:
                return event
            }
        }
    }

    func cancel() {
        finish()
        if completion != nil {
            completion?(nil)
            completion = nil
        }
    }

    private func finish() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll()
        if cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
    }

    private func redrawAll() {
        for window in windows {
            if let view = window.contentView as? WindowOverlayView {
                view.needsDisplay = true
            }
        }
    }
}

private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class WindowOverlayView: NSView {
    weak var overlayController: WindowCaptureOverlayController?
    var screen: NSScreen?

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Faint dim fill
        NSColor.black.withAlphaComponent(0.18).setFill()
        bounds.fill()

        guard let controller = overlayController else { return }
        let hovered = controller.hovered
        let screenFrame = screen?.frame ?? .zero

        // Highlight hovered window
        if let hovered = hovered, hovered.frame.intersects(screenFrame) {
            if let window = window {
                let localRect = window.convertFromScreen(hovered.frame)
                NSColor.systemCyan.withAlphaComponent(0.12).setFill()
                localRect.fill()
                
                NSColor.systemCyan.setStroke()
                let path = NSBezierPath(rect: localRect)
                path.lineWidth = 3
                path.stroke()

                // Draw pill with displayLabel
                let label = hovered.displayLabel
                let font = NSFont.systemFont(ofSize: 12, weight: .medium)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: NSColor.white
                ]
                let textSize = label.size(withAttributes: attributes)
                let padding: CGFloat = 8
                let pillRect = NSRect(
                    x: localRect.minX + 10,
                    y: localRect.maxY - textSize.height - padding * 2 - 10,
                    width: textSize.width + padding * 2,
                    height: textSize.height + padding
                )
                
                let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6)
                NSColor.black.withAlphaComponent(0.7).setFill()
                pillPath.fill()
                
                let textPoint = NSPoint(
                    x: pillRect.minX + padding,
                    y: pillRect.minY + padding / 2
                )
                label.draw(at: textPoint, withAttributes: attributes)
            }
        }

        // Draw centered top pill on screen containing mouse
        let mouseLocation = NSEvent.mouseLocation
        if let screen = screen, screen.frame.contains(mouseLocation) {
            let text = "Click a window to capture · Esc to cancel"
            let font = NSFont.systemFont(ofSize: 13, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.white
            ]
            let textSize = text.size(withAttributes: attributes)
            let padding: CGFloat = 10
            let pillWidth = textSize.width + padding * 2
            let pillHeight = textSize.height + padding
            let pillRect = NSRect(
                x: (bounds.width - pillWidth) / 2,
                y: bounds.height - pillHeight - 20,
                width: pillWidth,
                height: pillHeight
            )
            
            let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 8, yRadius: 8)
            NSColor.black.withAlphaComponent(0.6).setFill()
            pillPath.fill()
            
            let textPoint = NSPoint(
                x: pillRect.minX + padding,
                y: pillRect.minY + padding / 2
            )
            text.draw(at: textPoint, withAttributes: attributes)
        }
    }
}

@MainActor
final class CaptureCountdownOverlayController {
    private var panel: NSPanel?
    private var monitor: Any?
    private var completion: ((Bool) -> Void)?
    private var task: Task<Void, Never>?

    var isActive: Bool {
        panel != nil
    }

    func begin(seconds: Int, on screen: NSScreen, completion: @escaping (Bool) -> Void) {
        cancel()
        self.completion = completion

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 270, height: 48),
            styleMask: [.nonactivatingPanel, .titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true

        let view = CountdownView(seconds: seconds) { [weak self] in
            self?.cancel()
        }
        panel.contentView = view

        let screenFrame = screen.frame
        let panelSize = panel.frame.size
        let x = screenFrame.midX - panelSize.width / 2
        let y = screenFrame.maxY - panelSize.height - 50
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.cancel()
                return nil
            }
            return event
        }

        task = Task { @MainActor in
            let startSeconds = max(1, seconds)
            for remaining in stride(from: startSeconds, through: 1, by: -1) {
                if Task.isCancelled { break }
                view.update(seconds: remaining)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            
            if !Task.isCancelled {
                self.closePanel()
                try? await Task.sleep(nanoseconds: 80_000_000)
                self.completion?(true)
                self.completion = nil
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        closePanel()
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if completion != nil {
            completion?(false)
            completion = nil
        }
    }

    private func closePanel() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class CountdownView: NSView {
    private let label = NSTextField(labelWithString: "")
    private let cancelButton = NSButton(title: "Cancel", target: nil, action: nil)
    private let onCancel: () -> Void

    init(seconds: Int, onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
        super.init(frame: NSRect(x: 0, y: 0, width: 270, height: 48))
        
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        layer?.cornerRadius = 12

        label.font = NSFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        cancelButton.bezelStyle = .rounded
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cancelButton)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            cancelButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            cancelButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: cancelButton.leadingAnchor, constant: -8)
        ])

        update(seconds: seconds)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(seconds: Int) {
        label.stringValue = "Capturing in \(seconds)s…"
    }

    @objc private func cancelTapped() {
        onCancel()
    }
}

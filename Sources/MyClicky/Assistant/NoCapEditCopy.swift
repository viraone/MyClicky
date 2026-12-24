import AppKit
import ApplicationServices
import OSLog

private let noCapCopyLog = Logger(subsystem: "com.local.MyClicky", category: "NoCapEditCopy")

/// The phone's COPY AI CHAT key: presses the "Copy reply" button under the
/// newest AI reply in the NoCap Edit desktop app, so that reply is on the Mac
/// clipboard for CLAUDE PASTE, ENTER or a plain paste.
///
/// NoCap Edit only copies while it is the frontmost app, so it is brought
/// forward for the press and the app that was in front is put back after.
@MainActor
enum NoCapEditCopy {
    static let bundleID = "local.nocap-edit"

    private static var inFlight = false

    // MARK: - Pure helpers (unit tested)

    /// Whether an accessibility description is NoCap Edit's per-reply copy button.
    nonisolated static func isCopyReplyButton(description: String) -> Bool {
        description.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "copy reply"
    }

    /// The copy buttons come back in reply order, oldest first, so the newest
    /// reply's button is the last one. Nil when there are none.
    nonisolated static func newestIndex(count: Int) -> Int? {
        count > 0 ? count - 1 : nil
    }

    /// The line the phone parses: COPY_AI_CHAT_STATUS OK|FAIL, a tab, the message on one line.
    nonisolated static func statusLine(ok: Bool, message: String) -> String {
        "COPY_AI_CHAT_STATUS \(ok ? "OK" : "FAIL")\t" + message.replacingOccurrences(of: "\n", with: " ")
    }

    nonisolated static func successMessage(characters: Int) -> String {
        "AI reply copied to the Mac clipboard — \(characters) characters"
    }

    // MARK: - The whole run

    static func run() async -> ClaudeDesktopPaste.Result {
        guard !inFlight else {
            return fail("Already copying from NoCap Edit — give it a moment")
        }
        inFlight = true
        defer { inFlight = false }

        guard AXIsProcessTrusted() else {
            return fail("Allow Accessibility for Peeky on the Mac to copy from NoCap Edit")
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
            return fail("NoCap Edit isn't open on the Mac")
        }
        let previous = NSWorkspace.shared.frontmostApplication

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // Electron apps only publish their web content once an assistive
        // client asks, and fill the tree in over the next moments.
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        for window in AccessibilityFinder.windows(of: appElement) {
            if (AccessibilityFinder.attribute(window, kAXMinimizedAttribute) as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }

        guard let button = await waitFor(seconds: 6, { newestCopyButton(in: appElement) }) else {
            return fail("No AI reply to copy in NoCap Edit — open the coach chat first")
        }

        app.unhide()
        app.activate(options: [.activateAllWindows])
        guard await waitFor(seconds: 4, { isFrontmost() ? true : nil }) != nil else {
            return fail("NoCap Edit wouldn't come to the front")
        }
        try? await Task.sleep(for: .milliseconds(300))

        let board = NSPasteboard.general
        let before = board.changeCount
        AXUIElementPerformAction(button, kAXPressAction as CFString)
        let changed = await waitFor(seconds: 2.5) { board.changeCount != before ? true : nil }

        if let previous, previous.bundleIdentifier != bundleID {
            previous.activate()
        }

        guard changed != nil, let text = board.string(forType: .string), !text.isEmpty else {
            return fail("Pressed Copy in NoCap Edit, but nothing new reached the Mac clipboard")
        }
        ActivityLog.recordAction("copy-ai-chat", ["characters": String(text.count)])
        return ClaudeDesktopPaste.Result(ok: true, message: successMessage(characters: text.count))
    }

    // MARK: - Pieces

    private static func fail(_ message: String) -> ClaudeDesktopPaste.Result {
        noCapCopyLog.notice("copy ai chat: \(message, privacy: .public)")
        return ClaudeDesktopPaste.Result(ok: false, message: message)
    }

    private static func isFrontmost() -> Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID
    }

    /// Polls `check` every quarter second until it returns a value or the
    /// time runs out.
    private static func waitFor<T>(seconds: Double, _ check: () -> T?) async -> T? {
        let deadline = Date().addingTimeInterval(seconds)
        while true {
            if let value = check() { return value }
            if Date() >= deadline { return nil }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// The "Copy reply" button of the newest reply, from the first window that has any.
    private static func newestCopyButton(in appElement: AXUIElement) -> AXUIElement? {
        for window in AccessibilityFinder.windows(of: appElement) {
            var buttons: [AXUIElement] = []
            var visited = 0
            _ = AccessibilityFinder.search(window, budget: &visited) { element in
                if AccessibilityFinder.attribute(element, kAXRoleAttribute) as? String == kAXButtonRole,
                   let description = AccessibilityFinder.attribute(element, kAXDescriptionAttribute) as? String,
                   isCopyReplyButton(description: description) {
                    buttons.append(element)
                }
                return false
            }
            if let index = newestIndex(count: buttons.count) { return buttons[index] }
        }
        return nil
    }
}

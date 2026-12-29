import AppKit
import ApplicationServices
import OSLog

private let qwenPasteLog = Logger(subsystem: "com.local.MyClicky", category: "QwenPaste")

/// The phone's QWEN PASTE key: takes the image on the Mac clipboard (left
/// there by CAPTURE or ENTIRE SCREEN), puts it in the Qwen chat open in
/// Chrome and sends it.
@MainActor
enum QwenChatPaste {
    struct Result: Equatable {
        let ok: Bool
        let message: String
    }

    private static var inFlight = false

    /// Debug switch: paste into the chat box but never send. Enable with `defaults write com.local.MyClicky QwenPasteDryRun -bool true`.
    private static var dryRun: Bool { UserDefaults.standard.bool(forKey: "QwenPasteDryRun") }

    /// The status line the Mac broadcasts after a Qwen paste.
    nonisolated static func statusLine(ok: Bool, message: String) -> String {
        return "QWEN_PASTE_STATUS \(ok ? "OK" : "FAIL")\t" + message.replacingOccurrences(of: "\n", with: " ")
    }

    static func run(send: Bool = true) async -> Result {
        guard !inFlight else {
            return fail("Already pasting into the Qwen chat — give it a moment")
        }
        inFlight = true
        defer { inFlight = false }

        guard AXIsProcessTrusted() else {
            return fail("Allow Accessibility for Peeky on the Mac to paste into the Qwen chat")
        }
        guard ClaudeDesktopPaste.clipboardHasImage() else {
            return fail("No image on the Mac clipboard — tap CAPTURE or ENTIRE SCREEN first")
        }
        guard BrowserTabReader.selectTab(urlContains: "qwen") != nil
                || selectQwenTabByTitle() else {
            return fail("No Qwen chat tab open in Chrome — open it first")
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").first else {
            return fail("Chrome isn't running")
        }
        guard await waitFor(seconds: 4, { isFrontmostChrome() ? true : nil }) != nil else {
            return fail("Chrome wouldn't come to the front")
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // Chrome only publishes web content once an assistive client asks.
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        restoreIfMinimized(appElement)

        guard let box = await waitFor(seconds: 8, { promptBox(in: appElement) }) else {
            return fail("Couldn't find the Qwen chat's text box — open the chat tab first")
        }

        if !box.isFocused {
            MouseClicker.click(at: NSPoint(x: box.frame.midX, y: box.frame.midY))
            try? await Task.sleep(for: .milliseconds(300))
        }
        guard isFrontmostChrome() else {
            return fail("Chrome lost focus before the paste — nothing sent")
        }
        KeyboardTyper.press(KeyboardTyper.vKey, flags: .maskCommand)
        try? await Task.sleep(for: .milliseconds(600))

        if dryRun {
            ActivityLog.recordAction("qwen-paste", ["dryRun": "yes"])
            return Result(ok: true, message: "Dry run: pasted the image into the Qwen chat box, nothing sent")
        }

        if !send {
            ActivityLog.recordAction("qwen-paste", ["sent": "no"])
            return Result(ok: true, message: "Image pasted into the Qwen chat — type your message, then send it")
        }
        guard isFrontmostChrome() else {
            return fail("Chrome lost focus after the paste — the image is in the chat box, not sent")
        }
        KeyboardTyper.press(KeyboardTyper.returnKey)
        ActivityLog.recordAction("qwen-paste", ["sent": "yes"])
        return Result(ok: true, message: "Image sent to the Qwen chat")
    }

    /// Brings the Qwen chat tab in Chrome to the front without pasting anything.
    static func surfaceTab() async -> Bool {
        guard BrowserTabReader.selectTab(urlContains: "qwen") != nil
                || selectQwenTabByTitle() else { return false }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").first else { return false }
        app.activate(options: [.activateAllWindows])
        return await waitFor(seconds: 4, { isFrontmostChrome() ? true : nil }) != nil
    }

    /// The Qwen chat viewer is served from a local port whose URL carries no
    /// "qwen", so the tab title ("Qwen chat viewer") is the stable match.
    private static func selectQwenTabByTitle() -> Bool {
        let script = """
            tell application "Google Chrome"
                repeat with w in windows
                    try
                        set i to 0
                        repeat with t in tabs of w
                            set i to i + 1
                            set tl to title of t
                            if tl contains "Qwen" or tl contains "qwen" then
                                set active tab index of w to i
                                set minimized of w to false
                                set index of w to 1
                                return "1"
                            end if
                        end repeat
                    end try
                end repeat
            end tell
            return ""
            """
        var error: NSDictionary?
        let out = NSAppleScript(source: script)?.executeAndReturnError(&error)
        return out?.stringValue == "1"
    }

    private static func fail(_ message: String) -> Result {
        qwenPasteLog.notice("qwen paste: \(message, privacy: .public)")
        return Result(ok: false, message: message)
    }

    private static func isFrontmostChrome() -> Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.google.Chrome"
    }

    private static func waitFor<T>(seconds: Double, _ check: () -> T?) async -> T? {
        let deadline = Date().addingTimeInterval(seconds)
        while true {
            if let value = check() { return value }
            if Date() >= deadline { return nil }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    private static func restoreIfMinimized(_ appElement: AXUIElement) {
        for window in AccessibilityFinder.windows(of: appElement) {
            if (AccessibilityFinder.attribute(window, kAXMinimizedAttribute) as? Bool) == true {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }
    }

    /// The chat box: the lowest text area in Chrome's window, using the same
    /// candidate rules as ClaudeDesktopPaste's prompt box.
    private static func promptBox(in appElement: AXUIElement) -> ClaudeDesktopPaste.PromptCandidate? {
        var candidates: [ClaudeDesktopPaste.PromptCandidate] = []
        for window in AccessibilityFinder.windows(of: appElement) {
            let windowFrame = AccessibilityFinder.frame(of: window)
            var visited = 0
            _ = AccessibilityFinder.search(window, budget: &visited) { element in
                guard AccessibilityFinder.attribute(element, kAXRoleAttribute) as? String == kAXTextAreaRole,
                      let frame = AccessibilityFinder.frame(of: element) else { return false }
                if let windowFrame,
                   !windowFrame.insetBy(dx: 2, dy: 2).contains(NSPoint(x: frame.midX, y: frame.midY)) {
                    return false
                }
                let label = [kAXDescriptionAttribute, kAXTitleAttribute, kAXPlaceholderValueAttribute]
                    .compactMap { AccessibilityFinder.attribute(element, $0) as? String }
                    .joined(separator: " ")
                let focused = (AccessibilityFinder.attribute(element, kAXFocusedAttribute) as? Bool) == true
                candidates.append(ClaudeDesktopPaste.PromptCandidate(label: label, frame: frame, isFocused: focused))
                return false
            }
        }
        return ClaudeDesktopPaste.pickPromptBox(candidates)
    }
}

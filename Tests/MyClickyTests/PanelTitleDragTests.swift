import AppKit
import XCTest
@testable import MyClicky

@MainActor
final class PanelTitleDragTests: XCTestCase {
    private var pointer = NSPoint.zero

    private func makePanel() -> KeyablePanel {
        _ = NSApplication.shared
        let panel = KeyablePanel(contentRect: NSRect(x: 100, y: 100, width: 400, height: 200),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isTitleArea = { $0.y > 150 }
        panel.pointerLocation = { [unowned self] in pointer }
        return panel
    }

    private func send(_ type: NSEvent.EventType, to panel: KeyablePanel, at point: NSPoint) {
        pointer = panel.convertPoint(toScreen: point)
        panel.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
                                           windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                                           clickCount: 1, pressure: 1)!)
    }

    private func drag(_ panel: KeyablePanel, from start: NSPoint, by delta: CGSize) {
        send(.leftMouseDown, to: panel, at: start)
        let end = panel.convertPoint(toScreen: NSPoint(x: start.x + delta.width, y: start.y + delta.height))
        send(.leftMouseDragged, to: panel, at: panel.convertPoint(fromScreen: end))
        send(.leftMouseUp, to: panel, at: panel.convertPoint(fromScreen: end))
    }

    func testDraggingTheTopRowMovesTheWindow() {
        let panel = makePanel()
        let origin = panel.frame.origin
        drag(panel, from: NSPoint(x: 200, y: 180), by: CGSize(width: 60, height: -30))
        XCTAssertEqual(panel.frame.origin, NSPoint(x: origin.x + 60, y: origin.y - 30))
    }

    func testDraggingBelowTheTopRowDoesNot() {
        let panel = makePanel()
        let origin = panel.frame.origin
        drag(panel, from: NSPoint(x: 200, y: 80), by: CGSize(width: 60, height: -30))
        XCTAssertEqual(panel.frame.origin, origin)
    }

    func testAClickThatWobblesDoesNotMoveIt() {
        let panel = makePanel()
        let origin = panel.frame.origin
        drag(panel, from: NSPoint(x: 200, y: 180), by: CGSize(width: 2, height: 1))
        XCTAssertEqual(panel.frame.origin, origin)
    }
}

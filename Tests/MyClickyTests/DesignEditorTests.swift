import XCTest
import AppKit
import Combine
@testable import MyClicky

@MainActor
final class DesignEditorTests: XCTestCase {

    func testDragMovesElementAndUndoRestores() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.snapping = false
        model.addShape(.rectangle)
        let e = model.page.elements[0]
        let ox = e.frame.origin.x
        let oy = e.frame.origin.y
        let center = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let drag = DesignDragController()
        drag.began(at: center, tolerance: 5, rotateOffset: 0, extend: false, model: model)
        drag.moved(to: CGPoint(x: center.x + 100, y: center.y + 50), keepAspect: false, model: model)
        drag.ended(model: model)
        let moved = model.page.elements[0]
        XCTAssertEqual(moved.frame.origin.x, ox + 100, accuracy: 0.01)
        XCTAssertEqual(moved.frame.origin.y, oy + 50, accuracy: 0.01)
        model.undo()
        let restored = model.page.elements[0]
        XCTAssertEqual(restored.frame.origin.x, ox, accuracy: 0.01)
        XCTAssertEqual(restored.frame.origin.y, oy, accuracy: 0.01)
    }

    func testResizeFromBottomRightCorner() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.snapping = false
        model.addShape(.rectangle)
        let e = model.page.elements[0]
        let corner = CGPoint(x: e.frame.maxX, y: e.frame.maxY)
        let drag = DesignDragController()
        drag.began(at: corner, tolerance: 5, rotateOffset: 0, extend: false, model: model)
        drag.moved(to: CGPoint(x: corner.x + 40, y: corner.y + 40), keepAspect: false, model: model)
        drag.ended(model: model)
        let resized = model.page.elements[0]
        XCTAssertEqual(resized.frame.width, e.frame.width + 40, accuracy: 0.01)
        XCTAssertEqual(resized.frame.height, e.frame.height + 40, accuracy: 0.01)
    }

    func testClickThenAddShapeUndoRemovesEllipse() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.snapping = false
        model.addShape(.rectangle)
        let e = model.page.elements[0]
        let drag = DesignDragController()
        drag.began(at: CGPoint(x: e.frame.midX, y: e.frame.midY), tolerance: 5, rotateOffset: 0, extend: false, model: model)
        drag.ended(model: model)
        model.addShape(.ellipse)
        model.undo()
        XCTAssertEqual(model.page.elements.count, 1)
    }

    func testLockedElementDoesNotMove() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.snapping = false
        model.addShape(.rectangle)
        model.toggleLock()
        let e = model.page.elements[0]
        let ox = e.frame.origin.x
        let center = CGPoint(x: e.frame.midX, y: e.frame.midY)
        let drag = DesignDragController()
        drag.began(at: center, tolerance: 5, rotateOffset: 0, extend: false, model: model)
        drag.moved(to: CGPoint(x: center.x + 100, y: center.y + 50), keepAspect: false, model: model)
        drag.ended(model: model)
        XCTAssertEqual(model.page.elements[0].frame.origin.x, ox, accuracy: 0.01)
    }

    func testDrawingModeCreatesDrawingElement() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.snapping = false
        model.drawingMode = true
        let drag = DesignDragController()
        drag.began(at: CGPoint(x: 10, y: 10), tolerance: 5, rotateOffset: 0, extend: false, model: model)
        drag.moved(to: CGPoint(x: 110, y: 60), keepAspect: false, model: model)
        drag.ended(model: model)
        let el = model.page.elements.last!
        XCTAssertEqual(el.kind, .drawing)
        XCTAssertEqual(el.frame.width, 100, accuracy: 0.01)
        XCTAssertEqual(el.frame.height, 50, accuracy: 0.01)
    }

    func testStartFromImageSetsDocumentSize() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cg = CGContext(
            data: nil, width: 40, height: 20,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let img = NSImage(cgImage: cg.makeImage()!, size: NSSize(width: 40, height: 20))
        let model = DesignEditorModel(root: root)
        model.startFromImage(img, name: "Shot")
        XCTAssertEqual(model.document.width, 40, accuracy: 0.01)
        XCTAssertEqual(model.document.height, 20, accuracy: 0.01)
        XCTAssertEqual(model.page.elements.count, 1)
        XCTAssertEqual(model.page.elements[0].kind, .image)
    }

    func testEndGesturePublishesSoUndoButtonEnables() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.beginGesture()
        model.change { $0.name = "Moved" }
        var fired = 0
        let watch = model.objectWillChange.sink { fired += 1 }
        model.endGesture()
        XCTAssertGreaterThan(fired, 0)
        XCTAssertTrue(model.canUndo)
        watch.cancel()
    }

    func testDocumentIsSavedAndReloaded() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DesignEditorModel(root: root)
        model.addShape(.star)
        model.saveNow()
        let reloaded = DesignEditorModel(root: root)
        XCTAssertEqual(reloaded.page.elements.count, 1)
    }
}

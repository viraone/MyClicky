import XCTest
import CoreGraphics
@testable import MyClicky

final class CaptureTalkPlanTests: XCTestCase {
    private let line = CaptureTextLine(
        text: "From jo@example.com",
        rect: CGRect(x: 0.4, y: 0.5, width: 0.4, height: 0.05),
        words: [
            CaptureTextWord(start: 0, end: 4, rect: CGRect(x: 0.4, y: 0.5, width: 0.1, height: 0.05)),
            CaptureTextWord(start: 5, end: 19, rect: CGRect(x: 0.52, y: 0.5, width: 0.28, height: 0.05))
        ]
    )

    private func assertRect(
        _ actual: CGRect?,
        equals expected: CGRect,
        accuracy: Double = 0.0001,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let actual else {
            XCTFail("Expected a rect", file: file, line: line)
            return
        }
        XCTAssertEqual(actual.minX, expected.minX, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: accuracy, file: file, line: line)
    }

    func testTargetLine() {
        let target = CaptureTalkPlan.target(of: ["line": 0], lines: [line])
        assertRect(target, equals: line.rect)
    }

    func testTargetLineWithMatch() {
        let target = CaptureTalkPlan.target(of: ["line": 0, "match": "JO@EXAMPLE.COM"], lines: [line])
        assertRect(target, equals: CGRect(x: 0.52, y: 0.5, width: 0.28, height: 0.05))
    }

    func testTargetLineOutOfRange() {
        let target = CaptureTalkPlan.target(of: ["line": 5], lines: [line])
        XCTAssertNil(target)
    }

    func testTargetRect() {
        let target = CaptureTalkPlan.target(of: ["rect": [0.1, 0.2, 0.3, 0.1]], lines: [line])
        assertRect(target, equals: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1))
    }

    func testArrowAnnotation() throws {
        let annotations = CaptureTalkPlan.annotations(
            from: ["actions": [["type": "arrow", "line": 0]]],
            lines: [line],
            existing: [],
            color: .red,
            redactMode: .solid
        )
        XCTAssertEqual(annotations.count, 1)
        guard case let .arrow(start, end)? = annotations.first?.kind else {
            return XCTFail("Expected an arrow annotation")
        }
        XCTAssertEqual(start.x, 0.28, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.605, accuracy: 0.0001)
        XCTAssertEqual(end.x, 0.395, accuracy: 0.0001)
        XCTAssertEqual(end.y, 0.525, accuracy: 0.0001)
    }

    func testBlurAnnotationWithMatch() throws {
        let annotations = CaptureTalkPlan.annotations(
            from: ["actions": [["type": "blur", "line": 0, "match": "jo@example.com"]]],
            lines: [line],
            existing: [],
            color: .red,
            redactMode: .solid
        )
        XCTAssertEqual(annotations.count, 1)
        guard case let .redact(start, end, mode)? = annotations.first?.kind else {
            return XCTFail("Expected a redact annotation")
        }
        XCTAssertEqual(start.x, 0.516, accuracy: 0.0001)
        XCTAssertEqual(start.y, 0.496, accuracy: 0.0001)
        XCTAssertEqual(end.x, 0.804, accuracy: 0.0001)
        XCTAssertEqual(end.y, 0.554, accuracy: 0.0001)
        XCTAssertEqual(mode, .solid)
    }

    func testStepAnnotations() throws {
        let annotations = CaptureTalkPlan.annotations(
            from: ["actions": [["type": "step", "line": 0], ["type": "step", "line": 0]]],
            lines: [line],
            existing: [],
            color: .red,
            redactMode: .solid
        )
        XCTAssertEqual(annotations.count, 2)
        guard case let .step(firstNumber, _)? = annotations.first?.kind else {
            return XCTFail("Expected a step annotation")
        }
        guard case let .step(secondNumber, _)? = annotations.last?.kind else {
            return XCTFail("Expected a step annotation")
        }
        XCTAssertEqual(firstNumber, 1)
        XCTAssertEqual(secondNumber, 2)
    }

    func testUnknownTypeAndTextWithoutTextAreSkipped() {
        let annotations = CaptureTalkPlan.annotations(
            from: ["actions": [["type": "sparkle", "line": 0], ["type": "text", "line": 0]]],
            lines: [line],
            existing: [],
            color: .red,
            redactMode: .solid
        )
        XCTAssertTrue(annotations.isEmpty)
    }

    func testUserText() {
        let text = CaptureTalkPlan.userText(instruction: "arrow on email", lines: [line])
        XCTAssertTrue(text.contains("0 [0.400, 0.500, 0.400, 0.050] From jo@example.com"))
    }
}

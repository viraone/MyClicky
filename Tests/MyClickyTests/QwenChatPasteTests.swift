import XCTest
@testable import MyClicky

final class QwenChatPasteTests: XCTestCase {
    func testStatusLineOk() {
        let tab = String(UnicodeScalar(9))
        XCTAssertEqual(QwenChatPaste.statusLine(ok: true, message: "Image sent to the Qwen chat"),
                       "QWEN_PASTE_STATUS OK" + tab + "Image sent to the Qwen chat")
    }

    func testStatusLineFail() {
        let tab = String(UnicodeScalar(9))
        XCTAssertEqual(QwenChatPaste.statusLine(ok: false, message: "No image on the clipboard"),
                       "QWEN_PASTE_STATUS FAIL" + tab + "No image on the clipboard")
    }

    func testStatusLineFlattensNewlines() {
        let tab = String(UnicodeScalar(9))
        let newline = String(UnicodeScalar(10))
        XCTAssertEqual(QwenChatPaste.statusLine(ok: false, message: "a" + newline + "b"),
                       "QWEN_PASTE_STATUS FAIL" + tab + "a b")
    }
}

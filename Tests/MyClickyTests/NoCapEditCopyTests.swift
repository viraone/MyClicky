import XCTest
@testable import MyClicky

final class NoCapEditCopyTests: XCTestCase {
    func testCopyReplyButtonIsRecognised() {
        XCTAssertTrue(NoCapEditCopy.isCopyReplyButton(description: "Copy reply"))
        XCTAssertTrue(NoCapEditCopy.isCopyReplyButton(description: " copy reply "))
        XCTAssertFalse(NoCapEditCopy.isCopyReplyButton(description: "Copied"))
        XCTAssertFalse(NoCapEditCopy.isCopyReplyButton(description: "Copy"))
        XCTAssertFalse(NoCapEditCopy.isCopyReplyButton(description: ""))
    }

    func testNewestReplyIsTheLastButton() {
        XCTAssertNil(NoCapEditCopy.newestIndex(count: 0))
        XCTAssertEqual(NoCapEditCopy.newestIndex(count: 1), 0)
        XCTAssertEqual(NoCapEditCopy.newestIndex(count: 4), 3)
    }

    func testStatusLineOk() {
        let tab = String(UnicodeScalar(9))
        XCTAssertEqual(NoCapEditCopy.statusLine(ok: true, message: "done"),
                       "COPY_AI_CHAT_STATUS OK" + tab + "done")
    }

    func testStatusLineFailFlattensNewlines() {
        let tab = String(UnicodeScalar(9))
        let newline = String(UnicodeScalar(10))
        XCTAssertEqual(NoCapEditCopy.statusLine(ok: false, message: "a" + newline + "b"),
                       "COPY_AI_CHAT_STATUS FAIL" + tab + "a b")
    }

    func testSuccessMessageNamesTheLength() {
        XCTAssertTrue(NoCapEditCopy.successMessage(characters: 14).hasSuffix("14 characters"))
    }
}

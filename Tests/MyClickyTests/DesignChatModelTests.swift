import XCTest
@testable import MyClicky

@MainActor
final class DesignChatModelTests: XCTestCase {

    private func makeEditor() -> DesignEditorModel {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let editor = DesignEditorModel(root: root)
        editor.addText("Hello", size: 64)
        return editor
    }

    func testSendAppliesActionsAndUpdatesState() async {
        let editor = makeEditor()
        let id = DesignChatPlan.shortID(editor.page.elements[0].id)
        let chat = DesignChatModel { _, _, _ in
            ["reply": "Moved it.", "actions": [["type": "update", "id": id, "x": 5]]]
        }
        chat.draft = "move it"
        await chat.send(using: editor)
        XCTAssertEqual(editor.page.elements[0].x, 5)
        let msg = chat.messages(for: editor.document.id).last!
        XCTAssertEqual(msg.role, .assistant)
        XCTAssertEqual(msg.text, "Moved it.")
        XCTAssertEqual(msg.changes, 1)
        XCTAssertEqual(chat.draft, "")
        XCTAssertFalse(chat.busy)
    }

    func testUndoRevertsAction() async {
        let editor = makeEditor()
        let id = DesignChatPlan.shortID(editor.page.elements[0].id)
        let oldX = editor.page.elements[0].x
        let chat = DesignChatModel { _, _, _ in
            ["reply": "Moved it.", "actions": [["type": "update", "id": id, "x": 5]]]
        }
        chat.draft = "move it"
        await chat.send(using: editor)
        let msg = chat.messages(for: editor.document.id).last!
        XCTAssertTrue(chat.canUndo(msg, editor: editor))
        chat.undo(msg, editor: editor)
        XCTAssertEqual(editor.page.elements[0].x, oldX)
        XCTAssertFalse(chat.canUndo(msg, editor: editor))
    }

    func testManualChangeDisablesUndo() async {
        let editor = makeEditor()
        let id = DesignChatPlan.shortID(editor.page.elements[0].id)
        let chat = DesignChatModel { _, _, _ in
            ["reply": "Moved it.", "actions": [["type": "update", "id": id, "x": 5]]]
        }
        chat.draft = "move it"
        await chat.send(using: editor)
        let msg = chat.messages(for: editor.document.id).last!
        editor.update(editor.page.elements[0].id) { $0.y = 7 }
        XCTAssertFalse(chat.canUndo(msg, editor: editor))
    }

    func testMissingKeyGivesProblemMessage() async {
        let editor = makeEditor()
        let before = editor.document
        let chat = DesignChatModel { _, _, _ in throw DesignAI.MissingKey() }
        chat.draft = "do something"
        await chat.send(using: editor)
        let msg = chat.messages(for: editor.document.id).last!
        XCTAssertEqual(msg.role, .problem)
        XCTAssertEqual(editor.document, before)
    }

    func testEmptyDraftSendsNothing() async {
        let editor = makeEditor()
        let chat = DesignChatModel { _, _, _ in [:] }
        chat.draft = "   "
        await chat.send(using: editor)
        XCTAssertTrue(chat.messages(for: editor.document.id).isEmpty)
    }

    func testSecondRequestContainsHistory() async {
        let editor = makeEditor()
        let id = DesignChatPlan.shortID(editor.page.elements[0].id)
        var texts = [String]()
        let chat = DesignChatModel { _, userText, _ in
            texts.append(userText)
            return ["reply": "ok", "actions": [["type": "update", "id": id, "x": 5]]]
        }
        chat.draft = "first"
        await chat.send(using: editor)
        chat.draft = "second"
        await chat.send(using: editor)
        XCTAssertEqual(texts.count, 2)
        XCTAssertTrue(texts[1].contains("Conversation so far:"))
        XCTAssertTrue(texts[1].contains("first"))
    }

    func testClearEmptiesMessages() async {
        let editor = makeEditor()
        let chat = DesignChatModel { _, _, _ in ["reply": "ok"] }
        chat.draft = "hi"
        await chat.send(using: editor)
        XCTAssertFalse(chat.messages(for: editor.document.id).isEmpty)
        chat.clear(editor.document.id)
        XCTAssertTrue(chat.messages(for: editor.document.id).isEmpty)
    }
}

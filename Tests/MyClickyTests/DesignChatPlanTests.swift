import XCTest
@testable import MyClicky

final class DesignChatPlanTests: XCTestCase {
    func testDescribeContainsShortIDTextAndSelection() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        element.text.string = "Hello"
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let json = DesignChatPlan.describe(document, pageIndex: 0, selection: [element.id])
        XCTAssertTrue(json.contains(DesignChatPlan.shortID(element.id)))
        XCTAssertTrue(json.contains("Hello"))
        XCTAssertTrue(json.contains("\"selected\":true"))
        _ = pageID
    }

    func testUpdatePositionAndTextColor() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id),
             "x": 40, "y": 60, "textColor": "#FF0000"]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 1)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.x, 40, accuracy: 0.01)
        XCTAssertEqual(updated.y, 60, accuracy: 0.01)
        XCTAssertEqual(updated.text.color.hex, "#FF0000")
    }

    func testFontSizeGrowsHeightAndShiftsY() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        element.y = 100
        element.height = 50
        element.text.string = "Hi"
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id), "fontSize": 100]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.height, 125, accuracy: 0.01)
        XCTAssertEqual(updated.y, 62.5, accuracy: 0.01)
    }

    func testAddTextMultilineHeight() {
        var document = DesignDocument()
        document.pages[0].elements = []
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "add_text", "text": "A\nB", "fontSize": 100]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(document.pages[0].elements.count, 1)
        XCTAssertEqual(document.pages[0].elements[0].height, 250, accuracy: 0.01)
    }

    func testLockedElementNotUpdatedOrDeleted() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        element.locked = true
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let sid = DesignChatPlan.shortID(element.id)
        let updateActions: [[String: Any]] = [["type": "update", "id": sid, "x": 999]]
        XCTAssertEqual(DesignChatPlan.apply(updateActions, to: &document, pageID: pageID), 0)
        let deleteActions: [[String: Any]] = [["type": "delete", "id": sid]]
        XCTAssertEqual(DesignChatPlan.apply(deleteActions, to: &document, pageID: pageID), 0)
    }

    func testUpdateFillWithNamedColorOnRectangleReturnsZero() {
        var document = DesignDocument()
        var element = DesignElement(kind: .rectangle)
        element.fill = .solid(DesignColor(hex: "#00FF00"))
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id), "fill": "red"]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 0)
    }

    func testAddTextThenAddEllipseAppendsTwoElements() {
        var document = DesignDocument()
        document.pages[0].elements = []
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "add_text", "text": "X"],
            ["type": "add_shape", "shape": "ellipse"]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 2)
        XCTAssertEqual(document.pages[0].elements.count, 2)
        XCTAssertEqual(document.pages[0].elements[0].kind, .text)
        XCTAssertEqual(document.pages[0].elements[1].kind, .ellipse)
    }

    func testAddShapeImageAddsNothing() {
        var document = DesignDocument()
        document.pages[0].elements = []
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [["type": "add_shape", "shape": "image"]]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 0)
        XCTAssertEqual(document.pages[0].elements.count, 0)
    }

    func testDeleteExistingAndNonexistentReturnsOne() {
        var document = DesignDocument()
        var element = DesignElement(kind: .rectangle)
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "delete", "id": DesignChatPlan.shortID(element.id)],
            ["type": "delete", "id": "nothere"]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(document.pages[0].elements.count, 0)
    }

    func testBackMovesLastElementToFirst() {
        var document = DesignDocument()
        let a = DesignElement(kind: .rectangle)
        let b = DesignElement(kind: .ellipse)
        document.pages[0].elements = [a, b]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "back", "id": DesignChatPlan.shortID(b.id)]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(document.pages[0].elements[0].id, b.id)
    }

    func testBackgroundGradient() {
        var document = DesignDocument()
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "background", "color": "#000000", "color2": "#FFFFFF"]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        let bg = document.pages[0].background
        guard case let .gradient(c1, c2, angle) = bg else {
            return XCTFail("Expected gradient background")
        }
        XCTAssertEqual(c1.hex, "#000000")
        XCTAssertEqual(c2.hex, "#FFFFFF")
        XCTAssertEqual(angle, 90, accuracy: 0.01)
    }

    func testUnknownPageIDReturnsZero() {
        var document = DesignDocument()
        let actions: [[String: Any]] = [["type": "background", "color": "#000000"]]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: UUID())
        XCTAssertEqual(changed, 0)
    }

    func testFontSizeGrowsCenteredTextWidthAndHeight() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        element.x = 340
        element.width = 400
        element.y = 500
        element.height = 80
        element.text.size = 64
        element.text.string = "Hi"
        element.text.alignment = .center
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id), "fontSize": 128]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.width, 800, accuracy: 0.01)
        XCTAssertEqual(updated.x, 140, accuracy: 0.01)
        XCTAssertEqual(updated.height, 160, accuracy: 0.01)
        XCTAssertEqual(updated.y, 460, accuracy: 0.01)
    }

    func testFontSizeGrowsLeftAlignedTextClampsToPage() {
        var document = DesignDocument()
        var element = DesignElement(kind: .text)
        element.x = 0
        element.y = 10
        element.width = 900
        element.height = 80
        element.text.size = 64
        element.text.string = "Hi"
        element.text.alignment = .left
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id), "fontSize": 128]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.width, 1080, accuracy: 0.01)
        XCTAssertEqual(updated.x, 0, accuracy: 0.01)
        XCTAssertEqual(updated.height, 320, accuracy: 0.01)
        XCTAssertEqual(updated.y, 0, accuracy: 0.01)
    }

    func testAddImageWithWidth() {
        var document = DesignDocument()
        document.pages[0].elements = []
        let pageID = document.pages[0].id
        let pictures: [Int: DesignChatPlan.Picture] = [
            1: .init(file: "a.png", size: CGSize(width: 400, height: 200))
        ]
        let actions: [[String: Any]] = [
            ["type": "add_image", "attachment": 1, "width": 200]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID, pictures: pictures)
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(document.pages[0].elements.count, 1)
        let element = document.pages[0].elements[0]
        XCTAssertEqual(element.kind, .image)
        XCTAssertEqual(element.image.file, "a.png")
        XCTAssertEqual(element.width, 200, accuracy: 0.01)
        XCTAssertEqual(element.height, 100, accuracy: 0.01)
        XCTAssertEqual(element.x, 440, accuracy: 0.01)
        XCTAssertEqual(element.y, 490, accuracy: 0.01)
    }

    func testAddImageWithMissingAttachmentAddsNothing() {
        var document = DesignDocument()
        document.pages[0].elements = []
        let pageID = document.pages[0].id
        let pictures: [Int: DesignChatPlan.Picture] = [
            1: .init(file: "a.png", size: CGSize(width: 400, height: 200))
        ]
        let actions: [[String: Any]] = [
            ["type": "add_image", "attachment": 2]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID, pictures: pictures)
        XCTAssertEqual(changed, 0)
        XCTAssertEqual(document.pages[0].elements.count, 0)
    }

    func testUpdateImageAttachmentSwapsFile() {
        var document = DesignDocument()
        var element = DesignElement(kind: .image)
        element.image.file = "old.png"
        element.width = 50
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let pictures: [Int: DesignChatPlan.Picture] = [
            1: .init(file: "a.png", size: CGSize(width: 400, height: 200))
        ]
        let actions: [[String: Any]] = [
            ["type": "update", "id": DesignChatPlan.shortID(element.id), "attachment": 1]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID, pictures: pictures)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.image.file, "a.png")
        XCTAssertEqual(updated.width, 50, accuracy: 0.01)
    }

    func testAddCard() {
        var document = DesignDocument()
        document.width = 1080
        document.height = 1350
        var a = DesignElement(kind: .rectangle)
        a.x = 100
        a.y = 100
        a.width = 400
        a.height = 300
        var b = DesignElement(kind: .rectangle)
        b.x = 520
        b.y = 100
        b.width = 400
        b.height = 300
        document.pages[0].elements = [a, b]
        let pageID = document.pages[0].id
        let actions: [[String: Any]] = [
            ["type": "add_card", "name": "Sam Demo"]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID)
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(document.pages[0].elements.count, 3)
        var fresh = DesignDocument()
        fresh.width = 1080
        fresh.height = 1350
        fresh.pages[0].elements = [a, b]
        let freshPageID = fresh.pages[0].id
        let noName: [[String: Any]] = [
            ["type": "add_card"]
        ]
        let changedNoName = DesignChatPlan.apply(noName, to: &fresh, pageID: freshPageID)
        XCTAssertEqual(changedNoName, 0)
    }

    func testAssigningAttachmentsGivesCardTheAttachedPicture() {
        let actions: [[String: Any]] = [
            ["type": "add_card", "name": "Sam Demo"]
        ]
        let result = DesignChatPlan.assigningAttachments(actions, count: 1)
        XCTAssertEqual(result[0]["attachment"] as? Int, 1)
    }

    func testAssigningAttachmentsSkipsUsedAndReadsStrings() {
        let actions: [[String: Any]] = [
            ["type": "add_image", "attachment": "1"],
            ["type": "add_card", "name": "Sam Demo"]
        ]
        let result = DesignChatPlan.assigningAttachments(actions, count: 2)
        XCTAssertEqual(result[0]["attachment"] as? Int, 1)
        XCTAssertEqual(result[1]["attachment"] as? Int, 2)
    }

    func testAssigningAttachmentsWithNothingAttached() {
        let actions: [[String: Any]] = [
            ["type": "add_card", "name": "Sam Demo"]
        ]
        let result = DesignChatPlan.assigningAttachments(actions, count: 0)
        XCTAssertNil(result[0]["attachment"])
    }

    func testDescribeMarksEmptyPhotoBox() {
        var document = DesignDocument()
        var empty = DesignElement(kind: .image)
        empty.image.file = ""
        var filled = DesignElement(kind: .image)
        filled.image.file = "old.png"
        document.pages[0].elements = [empty, filled]
        let json = DesignChatPlan.describe(document, pageIndex: 0, selection: [])
        XCTAssertEqual(json.components(separatedBy: "emptyPhotoBox").count, 2)
    }

    func testAddImageFillsEmptyPhotoBox() {
        var document = DesignDocument()
        var element = DesignElement(kind: .image)
        element.image.file = ""
        element.x = 10
        element.y = 20
        element.width = 300
        element.height = 350
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let pictures: [Int: DesignChatPlan.Picture] = [
            1: .init(file: "a.png", size: CGSize(width: 400, height: 200))
        ]
        let actions: [[String: Any]] = [
            ["type": "add_image", "attachment": 1, "width": 450]
        ]
        let changed = DesignChatPlan.apply(actions, to: &document, pageID: pageID, pictures: pictures)
        XCTAssertEqual(changed, 1)
        XCTAssertEqual(document.pages[0].elements.count, 1)
        let updated = document.pages[0].elements[0]
        XCTAssertEqual(updated.image.file, "a.png")
        XCTAssertEqual(updated.x, 10, accuracy: 0.01)
        XCTAssertEqual(updated.width, 300, accuracy: 0.01)
    }

    func testAddImageWithPositionKeepsEmptyBox() {
        var document = DesignDocument()
        var element = DesignElement(kind: .image)
        element.image.file = ""
        element.x = 10
        element.y = 20
        element.width = 300
        element.height = 350
        document.pages[0].elements = [element]
        let pageID = document.pages[0].id
        let pictures: [Int: DesignChatPlan.Picture] = [
            1: .init(file: "a.png", size: CGSize(width: 400, height: 200))
        ]
        let actions: [[String: Any]] = [
            ["type": "add_image", "attachment": 1, "x": 0, "y": 0]
        ]
        DesignChatPlan.apply(actions, to: &document, pageID: pageID, pictures: pictures)
        XCTAssertEqual(document.pages[0].elements.count, 2)
        XCTAssertEqual(document.pages[0].elements[0].image.file, "")
    }
}

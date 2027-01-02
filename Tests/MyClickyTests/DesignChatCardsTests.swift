import XCTest
@testable import MyClicky

final class DesignChatCardsTests: XCTestCase {
    private func makePage() -> DesignPage {
        var page = DesignPage()
        let origins: [(x: Double, y: Double)] = [
            (x: 100, y: 100),
            (x: 520, y: 100),
            (x: 100, y: 420),
            (x: 520, y: 420)
        ]
        for origin in origins {
            var card = DesignElement(kind: .rectangle)
            card.x = origin.x
            card.y = origin.y
            card.width = 400
            card.height = 300
            page.elements.append(card)

            var label = DesignElement(kind: .text)
            label.x = origin.x + 50
            label.y = origin.y + 240
            label.width = 300
            label.height = 40
            label.text.string = "PAT DEMO"
            label.text.size = 40
            label.text.alignment = .center
            page.elements.append(label)
        }

        var bar = DesignElement(kind: .rectangle)
        bar.x = 0
        bar.y = 1150
        bar.width = 1080
        bar.height = 200
        bar.locked = true
        page.elements.append(bar)
        return page
    }

    func testAddsCardAndRearrangesGrid() {
        var page = makePage()
        let bar = page.elements.last!
        let size = CGSize(width: 1080, height: 1350)

        let didAdd = DesignChatCards.add(name: "Sam Demo", pictureFile: nil, to: &page, size: size)

        XCTAssertTrue(didAdd)
        XCTAssertEqual(page.elements.count, 11)

        let first = page.elements[0]
        XCTAssertEqual(first.x, 100, accuracy: 0.5)
        XCTAssertEqual(first.y, 205, accuracy: 0.5)
        XCTAssertEqual(first.width, 262.67, accuracy: 0.5)
        XCTAssertEqual(first.height, 197, accuracy: 0.5)

        let newRectangle = page.elements[page.elements.count - 2]
        XCTAssertEqual(newRectangle.kind, .rectangle)
        XCTAssertEqual(newRectangle.x, 518, accuracy: 0.5)
        XCTAssertEqual(newRectangle.y, 418, accuracy: 0.5)

        let newText = page.elements[page.elements.count - 1]
        XCTAssertEqual(newText.kind, .text)
        XCTAssertEqual(newText.text.string, "SAM DEMO")
        XCTAssertEqual(newText.width, 262.67, accuracy: 0.5)

        guard let barAfter = page.elements.first(where: { $0.id == bar.id }) else {
            XCTFail("The locked bar should still be on the page")
            return
        }
        XCTAssertEqual(barAfter.x, 0, accuracy: 0.5)
        XCTAssertEqual(barAfter.y, 1150, accuracy: 0.5)
        XCTAssertEqual(barAfter.width, 1080, accuracy: 0.5)
        XCTAssertEqual(barAfter.height, 200, accuracy: 0.5)
        XCTAssertTrue(barAfter.locked)
    }

    func testPageWithNoRectanglesReturnsFalseAndIsUnchanged() {
        var page = DesignPage()
        var text = DesignElement(kind: .text)
        text.x = 150
        text.y = 200
        text.width = 300
        text.height = 40
        text.text.string = "Hello"
        page.elements = [text]
        let original = page

        let changed = DesignChatCards.add(
            name: "Sam Demo",
            pictureFile: nil,
            to: &page,
            size: CGSize(width: 1080, height: 1350)
        )

        XCTAssertFalse(changed)
        XCTAssertEqual(page, original)
    }

    func testSwapsTwoWholeCards() {
        var page = makePage()
        page.elements[1].text.string = "AL ONE"
        page.elements[7].text.string = "BO TWO"

        let didSwap = DesignChatCards.swap(
            "al one",
            "Bo Two",
            in: &page,
            size: CGSize(width: 1080, height: 1080)
        )

        XCTAssertTrue(didSwap)
        XCTAssertEqual(page.elements.count, 9)

        XCTAssertEqual(page.elements[0].x, 520, accuracy: 0.5)
        XCTAssertEqual(page.elements[0].y, 420, accuracy: 0.5)
        XCTAssertEqual(page.elements[1].x, 570, accuracy: 0.5)
        XCTAssertEqual(page.elements[1].y, 660, accuracy: 0.5)
        XCTAssertEqual(page.elements[6].x, 100, accuracy: 0.5)
        XCTAssertEqual(page.elements[6].y, 100, accuracy: 0.5)
        XCTAssertEqual(page.elements[7].x, 150, accuracy: 0.5)
        XCTAssertEqual(page.elements[7].y, 340, accuracy: 0.5)
        XCTAssertEqual(page.elements[2].x, 520, accuracy: 0.5)
        XCTAssertEqual(page.elements[2].y, 100, accuracy: 0.5)
        XCTAssertEqual(page.elements[8].x, 0, accuracy: 0.5)
        XCTAssertEqual(page.elements[8].y, 1150, accuracy: 0.5)
    }

    func testSwapWithUnknownNameChangesNothing() {
        var page = makePage()
        page.elements[1].text.string = "AL ONE"
        let original = page

        let didSwap = DesignChatCards.swap(
            "AL ONE",
            "NOBODY",
            in: &page,
            size: CGSize(width: 1080, height: 1080)
        )

        XCTAssertFalse(didSwap)
        XCTAssertEqual(page, original)
    }
}

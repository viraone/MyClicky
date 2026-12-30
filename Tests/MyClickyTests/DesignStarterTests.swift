import XCTest
@testable import MyClicky

final class DesignStarterTests: XCTestCase {
    func testEveryStarterFitsItsOwnPage() {
        for starter in DesignStarter.allCases {
            let doc = starter.document()
            XCTAssertFalse(doc.pages[0].elements.isEmpty, starter.title)
            let page = CGRect(x: 0, y: 0, width: doc.width, height: doc.height)
            for element in doc.pages[0].elements {
                XCTAssertTrue(page.contains(element.frame), "\(starter.title): \(element.kind) \(element.frame)")
            }
        }
        XCTAssertEqual(DesignStarter.showFlyer.document().size, CGSize(width: 1275, height: 1650))
        XCTAssertEqual(DesignStarter.slide.document().size, CGSize(width: 1920, height: 1080))
    }
}

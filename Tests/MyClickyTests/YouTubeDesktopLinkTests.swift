import XCTest
@testable import MyClicky

final class YouTubeDesktopLinkTests: XCTestCase {

    func testStep() {
        XCTAssertEqual(YouTubeDesktopWire.step(for: "OPEN"), .open)
        XCTAssertEqual(YouTubeDesktopWire.step(for: "  OPEN "), .open)
        XCTAssertEqual(YouTubeDesktopWire.step(for: ""), .ignore)
        XCTAssertEqual(YouTubeDesktopWire.step(for: "   "), .ignore)
        XCTAssertEqual(YouTubeDesktopWire.step(for: "PLAYPAUSE"), .forward("PLAYPAUSE"))
        XCTAssertEqual(YouTubeDesktopWire.step(for: "SEARCH cat\nvideos"), .forward("SEARCH cat videos"))
        XCTAssertEqual(YouTubeDesktopWire.step(for: "SEARCH " + String(repeating: "a", count: 400)), .forward("SEARCH " + String(repeating: "a", count: 293)))
    }

    func testTabletLine() {
        XCTAssertEqual(YouTubeDesktopWire.tabletLine(fromAppLine: "STATE PLAYING 12 300 Me at the zoo"), "YTD_STATE PLAYING 12 300 Me at the zoo")
        XCTAssertEqual(YouTubeDesktopWire.tabletLine(fromAppLine: "  STATE IDLE 0 0 \n"), "YTD_STATE IDLE 0 0")
        XCTAssertNil(YouTubeDesktopWire.tabletLine(fromAppLine: "HELLO"))
        XCTAssertNil(YouTubeDesktopWire.tabletLine(fromAppLine: ""))
        XCTAssertNil(YouTubeDesktopWire.tabletLine(fromAppLine: "STATE"))
    }

    func testTakeLines() {
        var buffer = Data("STATE IDLE 0 0\nSTATE PLA".utf8)
        XCTAssertEqual(YouTubeDesktopWire.takeLines(from: &buffer), ["STATE IDLE 0 0"])
        XCTAssertEqual(buffer, Data("STATE PLA".utf8))
        buffer.append(Data("YING 1 19 T\n\n".utf8))
        XCTAssertEqual(YouTubeDesktopWire.takeLines(from: &buffer), ["STATE PLAYING 1 19 T"])
        XCTAssertEqual(buffer, Data())
    }

    func testClosedLine() {
        XCTAssertEqual(YouTubeDesktopWire.closedLine, "YTD_STATE CLOSED 0 0")
    }
}

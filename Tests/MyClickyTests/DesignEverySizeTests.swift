import XCTest
@testable import MyClicky

@MainActor
final class DesignEverySizeTests: XCTestCase {
    func testMakeEverySize() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: out)
        }

        let model = DesignEditorModel(root: root)
        let made = model.makeEverySize(exportingTo: out)
        XCTAssertEqual(made, 2)

        let pngs = try FileManager.default.contentsOfDirectory(atPath: out.path)
            .filter { ($0 as NSString).pathExtension == "png" }
        XCTAssertEqual(pngs.count, 3)

        let designs = DesignStore.list(root: root)
        XCTAssertEqual(designs.count, 3)
        XCTAssertEqual(designs.first?.id, model.document.id)
    }
}

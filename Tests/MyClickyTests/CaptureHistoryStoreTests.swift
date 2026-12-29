import XCTest
@testable import MyClicky

final class CaptureHistoryStoreTests: XCTestCase {

    func testSaveAndLoadRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("test-capture-history-\(UUID().uuidString).json")
        
        defer {
            try? FileManager.default.removeItem(at: fileURL)
        }
        
        let date1 = Date(timeIntervalSince1970: 1_700_000_000)
        let date2 = Date(timeIntervalSince1970: 1_700_000_100)
        
        let entry1 = CaptureHistoryEntry(
            filePath: "/path/to/file1",
            fileName: "file1.png",
            kind: .image,
            date: date1,
            ocrText: "Text 1"
        )
        
        let entry2 = CaptureHistoryEntry(
            filePath: "/path/to/file2",
            fileName: "file2.pdf",
            kind: .file,
            date: date2,
            ocrText: "Text 2"
        )
        
        let entries = [entry1, entry2]
        
        CaptureHistoryStore.save(entries, to: fileURL)
        
        let loadedEntries = CaptureHistoryStore.load(from: fileURL)
        
        XCTAssertEqual(loadedEntries.count, 2)
        XCTAssertEqual(loadedEntries, entries)
    }

    func testUpsertDeduplicatesByPathAndMovesToFront() {
        var entries = [
            CaptureHistoryEntry(filePath: "/path/to/file1", fileName: "file1.png", kind: .image, ocrText: "old text"),
            CaptureHistoryEntry(filePath: "/path/to/file2", fileName: "file2.png", kind: .image, ocrText: "other text")
        ]
        
        let newEntry = CaptureHistoryEntry(filePath: "/path/to/file1", fileName: "file1.png", kind: .image, ocrText: "new text")
        
        CaptureHistoryStore.upsert(newEntry, into: &entries)
        
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].filePath, "/path/to/file1")
        XCTAssertEqual(entries[0].ocrText, "new text")
        XCTAssertEqual(entries[1].filePath, "/path/to/file2")
    }

    func testFilterMatchesFileNameAndOCRTextCaseInsensitively() {
        let entries = [
            CaptureHistoryEntry(filePath: "/path/invoice.png", fileName: "invoice.png", kind: .image, ocrText: "Total: $100"),
            CaptureHistoryEntry(filePath: "/path/qw5.png", fileName: "qw5.png", kind: .image, ocrText: "Random text")
        ]
        
        let blankResult = CaptureHistoryStore.filter(entries, query: "")
        XCTAssertEqual(blankResult.count, 2)
        
        let totalResult = CaptureHistoryStore.filter(entries, query: "total")
        XCTAssertEqual(totalResult.count, 1)
        XCTAssertEqual(totalResult.first?.fileName, "invoice.png")
        
        let qw5Result = CaptureHistoryStore.filter(entries, query: "qw5")
        XCTAssertEqual(qw5Result.count, 1)
        XCTAssertEqual(qw5Result.first?.fileName, "qw5.png")
        
        let noMatchResult = CaptureHistoryStore.filter(entries, query: "nomatch")
        XCTAssertEqual(noMatchResult.count, 0)
    }

    @MainActor
    func testStaleOCRResultDoesNotOverwriteNewerGeneration() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let tempURL = tempDir.appendingPathComponent("test-capture-history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let path = "/path/to/file1"
        var entries = [
            CaptureHistoryEntry(filePath: path, fileName: "file1.png", kind: .image, ocrText: "secret")
        ]
        CaptureHistoryStore.save(entries, to: tempURL)

        let tracker = CaptureHistoryOCRTracker()
        let gen1 = tracker.begin(for: path)
        let gen2 = tracker.begin(for: path)
        CaptureHistoryStore.updateOCR("", for: path, in: &entries, to: tempURL)

        let staleApplied = CaptureHistoryStore.applyOCRResult("secret", for: path, generation: gen1, tracker: tracker, in: &entries, to: tempURL)
        XCTAssertFalse(staleApplied)
        XCTAssertEqual(entries[0].ocrText, "")
        XCTAssertEqual(CaptureHistoryStore.load(from: tempURL)[0].ocrText, "")

        let freshApplied = CaptureHistoryStore.applyOCRResult("after edit", for: path, generation: gen2, tracker: tracker, in: &entries, to: tempURL)
        XCTAssertTrue(freshApplied)
        XCTAssertEqual(entries[0].ocrText, "after edit")
        XCTAssertEqual(CaptureHistoryStore.load(from: tempURL)[0].ocrText, "after edit")
    }

    @MainActor
    func testReplaceOCRWithEmptyClearsStoredText() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let tempURL = tempDir.appendingPathComponent("test-capture-history-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let path = "/path/to/file1"
        var entries = [
            CaptureHistoryEntry(filePath: path, fileName: "file1.png", kind: .image, ocrText: "sensitive email")
        ]
        CaptureHistoryStore.save(entries, to: tempURL)

        let tracker = CaptureHistoryOCRTracker()
        let gen = tracker.begin(for: path)
        CaptureHistoryStore.updateOCR("", for: path, in: &entries, to: tempURL)

        let applied = CaptureHistoryStore.applyOCRResult("", for: path, generation: gen, tracker: tracker, in: &entries, to: tempURL)
        XCTAssertTrue(applied)
        XCTAssertEqual(entries[0].ocrText, "")
        XCTAssertEqual(CaptureHistoryStore.load(from: tempURL)[0].ocrText, "")
    }
}

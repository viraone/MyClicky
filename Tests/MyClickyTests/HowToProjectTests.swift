import XCTest
@testable import MyClicky

final class HowToProjectTests: XCTestCase {
    private var folder: URL!
    private var project: HowToProject!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("HowToProjectTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try makeProject()
        project = HowToProject(folder: folder)
    }

    override func tearDownWithError() throws {
        if let folder {
            try? FileManager.default.removeItem(at: folder)
        }
        folder = nil
        project = nil
        try super.tearDownWithError()
    }

    func testIsHowTo() throws {
        XCTAssertTrue(HowToProject.isHowTo(folder: folder))
        XCTAssertEqual(project.storyboardURL, folder.appendingPathComponent("storyboard.json"))

        let other = folder.appendingPathComponent("other", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try writeJSON(["kind": "documentary"], to: other.appendingPathComponent("howto.json"))
        XCTAssertFalse(HowToProject.isHowTo(folder: other))

        let empty = folder.appendingPathComponent("empty", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        XCTAssertFalse(HowToProject.isHowTo(folder: empty))
    }

    func testStepsReadsFieldsAndTimes() throws {
        XCTAssertEqual(try project.title(), "Demo video")
        XCTAssertEqual(try project.outputName(), "demo")

        let parts = try project.steps()
        XCTAssertEqual(parts.map(\.id), ["title", "step1", "step2", "step3", "end"])
        XCTAssertEqual(parts.map(\.kind), ["title", "step", "step", "step", "end"])

        XCTAssertEqual(parts[0].caption, "Demo video")
        XCTAssertEqual(parts[0].subtitle, "About 1 minute")
        XCTAssertEqual(parts[0].spoken, "Demo video. About 1 minute.")
        XCTAssertEqual(parts[0].tip, "")
        XCTAssertEqual(parts[0].headline, "")

        XCTAssertEqual(parts[1].caption, "Open the link.")
        XCTAssertEqual(parts[1].tip, "Opened in WhatsApp? Copy the link.")
        XCTAssertEqual(parts[1].spoken, "Step one. Open the link. Opened in WhatsApp? Copy the link.")
        XCTAssertEqual(parts[1].subtitle, "")
        XCTAssertEqual(parts[1].headline, "")

        XCTAssertEqual(parts[2].caption, "Tap Share.")
        XCTAssertEqual(parts[2].tip, "")
        XCTAssertEqual(parts[2].spoken, "Step two. Tap Share.")

        XCTAssertEqual(parts[3].caption, "Tap Add.")
        XCTAssertEqual(parts[3].spoken, "Step three. Tap Add.")

        XCTAssertEqual(parts[4].caption, "Find the icon.")
        XCTAssertEqual(parts[4].headline, "That's it!")
        XCTAssertEqual(parts[4].spoken, "That's it! Find the icon.")

        let start0 = try XCTUnwrap(parts[0].start)
        let end0 = try XCTUnwrap(parts[0].end)
        XCTAssertEqual(start0, 0.0, accuracy: 0.0001)
        XCTAssertEqual(end0, 4.5, accuracy: 0.0001)

        let start1 = try XCTUnwrap(parts[1].start)
        let end1 = try XCTUnwrap(parts[1].end)
        XCTAssertEqual(start1, 4.5, accuracy: 0.0001)
        XCTAssertEqual(end1, 12.0, accuracy: 0.0001)

        let start2 = try XCTUnwrap(parts[2].start)
        let end2 = try XCTUnwrap(parts[2].end)
        XCTAssertEqual(start2, 12.0, accuracy: 0.0001)
        XCTAssertEqual(end2, 17.5, accuracy: 0.0001)

        let start3 = try XCTUnwrap(parts[3].start)
        let end3 = try XCTUnwrap(parts[3].end)
        XCTAssertEqual(start3, 17.5, accuracy: 0.0001)
        XCTAssertEqual(end3, 23.0, accuracy: 0.0001)

        let start4 = try XCTUnwrap(parts[4].start)
        let end4 = try XCTUnwrap(parts[4].end)
        XCTAssertEqual(start4, 23.0, accuracy: 0.0001)
        XCTAssertEqual(end4, 29.5, accuracy: 0.0001)
    }

    func testStepsWithoutTimelineHaveNoTimes() throws {
        try FileManager.default.removeItem(at: folder.appendingPathComponent("timeline.json"))
        let parts = try project.steps()
        XCTAssertEqual(parts.count, 5)
        for part in parts {
            XCTAssertNil(part.start)
            XCTAssertNil(part.end)
        }
    }

    func testDescribeUntouchedProject() throws {
        let expected = [
            "Film: \"Demo video\", 5 parts, 0:29.5 long.",
            "This video is built from a storyboard. The narrator reads only the \"spoken\" text. The \"caption\" and \"tip\" are the text people read on screen.",
            "Parts (times are where each one plays in the video right now):",
            "1. id=title 0:00.0-0:04.5",
            "   caption: \"Demo video\"",
            "   subtitle: \"About 1 minute\"",
            "   spoken: \"Demo video. About 1 minute.\"",
            "2. id=step1 0:04.5-0:12.0",
            "   caption: \"Open the link.\"",
            "   tip: \"Opened in WhatsApp? Copy the link.\"",
            "   spoken: \"Step one. Open the link. Opened in WhatsApp? Copy the link.\"",
            "3. id=step2 0:12.0-0:17.5",
            "   caption: \"Tap Share.\"",
            "   spoken: \"Step two. Tap Share.\"",
            "4. id=step3 0:17.5-0:23.0",
            "   caption: \"Tap Add.\"",
            "   spoken: \"Step three. Tap Add.\"",
            "5. id=end 0:23.0-0:29.5",
            "   caption: \"Find the icon.\"",
            "   headline: \"That's it!\"",
            "   spoken: \"That's it! Find the icon.\"",
        ].joined(separator: "\n")

        let text = try project.describe()
        XCTAssertEqual(text, expected)
        XCTAssertFalse(text.hasSuffix("\n"))
        XCTAssertFalse(project.isDirty)
    }

    func testDescribeWithoutTimelineUsesUnknownLength() throws {
        try FileManager.default.removeItem(at: folder.appendingPathComponent("timeline.json"))
        let text = try project.describe()
        XCTAssertTrue(text.hasPrefix("Film: \"Demo video\", 5 parts, unknown length."))
        XCTAssertTrue(text.contains("1. id=title\n   caption: \"Demo video\""))
    }

    func testDescribeAfterEditShowsDirtyLine() throws {
        try project.setText(stepID: "step2", field: .caption, text: "Tap Share now.")
        let text = try project.describe()
        XCTAssertTrue(text.hasPrefix("Film: \"Demo video\", 5 parts, 0:29.5 long."))
        XCTAssertTrue(text.contains("   caption: \"Tap Share now.\""))
        XCTAssertFalse(text.contains("   caption: \"Tap Share.\""))
        XCTAssertTrue(text.hasSuffix("\nEdited but not rendered yet. Call render when all edits are done."))
    }

    func testSetTextChangesOnlyThatFieldAndPreservesOtherKeys() throws {
        let storyboardURL = folder.appendingPathComponent("storyboard.json")
        try project.setText(stepID: "step1", field: .caption, text: "  Open it.  ")

        XCTAssertTrue(project.hasBackup)
        XCTAssertTrue(project.isDirty)

        let parts = try project.steps()
        XCTAssertEqual(parts[1].caption, "Open it.")
        XCTAssertEqual(parts[1].tip, "Opened in WhatsApp? Copy the link.")
        XCTAssertEqual(parts[1].spoken, "Step one. Open the link. Opened in WhatsApp? Copy the link.")
        XCTAssertEqual(parts[0].caption, "Demo video")
        XCTAssertEqual(parts[4].headline, "That's it!")

        let root = try jsonObject(at: storyboardURL)
        XCTAssertEqual(root["name"] as? String, "demo")
        XCTAssertEqual(root["assets_dir"] as? String, "/tmp/assets")
        XCTAssertEqual(root["url"] as? String, "x.com")

        let rawSteps = try XCTUnwrap(root["steps"] as? [[String: Any]])
        XCTAssertEqual(rawSteps.count, 3)
        XCTAssertEqual(rawSteps[0]["caption"] as? String, "Open it.")
        XCTAssertEqual(rawSteps[0]["image"] as? String, "s1.png")
        XCTAssertEqual(rawSteps[0]["min_seconds"] as? Int, 6)
        XCTAssertEqual(rawSteps[0]["card"] as? Bool, true)
        XCTAssertEqual(rawSteps[1]["caption"] as? String, "Tap Share.")
        XCTAssertEqual(rawSteps[2]["caption"] as? String, "Tap Add.")

        let titlePart = try XCTUnwrap(root["title"] as? [String: Any])
        XCTAssertEqual(titlePart["caption"] as? String, "Demo video")
        XCTAssertEqual(titlePart["subtitle"] as? String, "About 1 minute")
        XCTAssertEqual(titlePart["min_seconds"] as? Int, 4)

        let endPart = try XCTUnwrap(root["end"] as? [String: Any])
        XCTAssertEqual(endPart["headline"] as? String, "That's it!")
        XCTAssertEqual(endPart["min_seconds"] as? Int, 5)
    }

    func testEmptyTipRemovesTheTipKey() throws {
        let storyboardURL = folder.appendingPathComponent("storyboard.json")
        try project.setText(stepID: "step1", field: .tip, text: "   ")

        let root = try jsonObject(at: storyboardURL)
        let rawSteps = try XCTUnwrap(root["steps"] as? [[String: Any]])
        XCTAssertNil(rawSteps[0]["tip"])
        XCTAssertEqual(rawSteps[0]["caption"] as? String, "Open the link.")
        XCTAssertEqual(rawSteps[0]["spoken"] as? String, "Step one. Open the link. Opened in WhatsApp? Copy the link.")

        let parts = try project.steps()
        XCTAssertEqual(parts[1].tip, "")
        XCTAssertTrue(project.hasBackup)
        XCTAssertTrue(project.isDirty)
    }

    func testEmptyTextIsRefusedWithoutBackup() throws {
        let storyboardURL = folder.appendingPathComponent("storyboard.json")
        let originalData = try Data(contentsOf: storyboardURL)

        XCTAssertThrowsError(try project.setText(stepID: "step1", field: .spoken, text: "   ")) { error in
            self.assertRefused(error, "spoken cannot be empty.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "step1", field: .caption, text: "\n")) { error in
            self.assertRefused(error, "caption cannot be empty.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "title", field: .subtitle, text: " ")) { error in
            self.assertRefused(error, "subtitle cannot be empty.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "end", field: .headline, text: "")) { error in
            self.assertRefused(error, "headline cannot be empty.")
        }

        XCTAssertFalse(project.hasBackup)
        XCTAssertFalse(project.isDirty)
        let afterData = try Data(contentsOf: storyboardURL)
        XCTAssertEqual(afterData, originalData)
        let parts = try project.steps()
        XCTAssertEqual(parts[1].spoken, "Step one. Open the link. Opened in WhatsApp? Copy the link.")
    }

    func testWrongFieldForPartIsRefused() throws {
        XCTAssertThrowsError(try project.setText(stepID: "title", field: .tip, text: "Tip.")) { error in
            self.assertRefused(error, "The title part has no tip.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "title", field: .headline, text: "Head.")) { error in
            self.assertRefused(error, "The title part has no headline.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "step1", field: .subtitle, text: "Sub.")) { error in
            self.assertRefused(error, "The step1 part has no subtitle.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "step1", field: .headline, text: "Head.")) { error in
            self.assertRefused(error, "The step1 part has no headline.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "end", field: .tip, text: "Tip.")) { error in
            self.assertRefused(error, "The end part has no tip.")
        }
        XCTAssertThrowsError(try project.setText(stepID: "end", field: .subtitle, text: "Sub.")) { error in
            self.assertRefused(error, "The end part has no subtitle.")
        }
        XCTAssertFalse(project.hasBackup)
        XCTAssertFalse(project.isDirty)
    }

    func testUnknownPartID() throws {
        XCTAssertThrowsError(try project.setText(stepID: "nope", field: .spoken, text: "Words.")) { error in
            self.assertUnknownScene(error, id: "nope")
        }
        XCTAssertThrowsError(try project.setText(stepID: "step4", field: .spoken, text: "Words.")) { error in
            self.assertUnknownScene(error, id: "step4")
        }
        XCTAssertThrowsError(try project.setText(stepID: "step0", field: .spoken, text: "Words.")) { error in
            self.assertUnknownScene(error, id: "step0")
        }
        XCTAssertFalse(project.hasBackup)
    }

    func testBackupIsCreatedOnce() throws {
        let storyboardURL = folder.appendingPathComponent("storyboard.json")
        let backupURL = folder.appendingPathComponent(HowToProject.backupFolderName)
        let originalData = try Data(contentsOf: storyboardURL)

        try project.setText(stepID: "step1", field: .spoken, text: "First change.")
        let firstBackup = try Data(contentsOf: backupURL.appendingPathComponent("storyboard.json"))
        XCTAssertEqual(firstBackup, originalData)

        try project.setText(stepID: "step2", field: .spoken, text: "Second change.")
        let secondBackup = try Data(contentsOf: backupURL.appendingPathComponent("storyboard.json"))
        XCTAssertEqual(secondBackup, originalData)

        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.appendingPathComponent("timeline.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.appendingPathComponent("script.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: backupURL.appendingPathComponent("documentary.mp4").path))
    }

    func testPublishRenderMovesFilesRewritesScriptAndClearsDirty() throws {
        try project.setText(stepID: "step2", field: .caption, text: "Tap Share now.")
        XCTAssertTrue(project.isDirty)

        let fm = FileManager.default
        let narratedURL = folder.appendingPathComponent("demo-narrated.mp4")
        let plainURL = folder.appendingPathComponent("demo.mp4")
        let workURL = folder.appendingPathComponent("work", isDirectory: true)
        try Data("narrated".utf8).write(to: narratedURL)
        try Data("plain".utf8).write(to: plainURL)
        try fm.createDirectory(at: workURL, withIntermediateDirectories: true)
        try Data("frame".utf8).write(to: workURL.appendingPathComponent("frame.png"))

        try project.publishRender()

        XCTAssertFalse(project.isDirty)
        XCTAssertFalse(fm.fileExists(atPath: narratedURL.path))
        XCTAssertFalse(fm.fileExists(atPath: plainURL.path))
        XCTAssertFalse(fm.fileExists(atPath: workURL.path))
        let movie = try Data(contentsOf: folder.appendingPathComponent("documentary.mp4"))
        XCTAssertEqual(movie, Data("narrated".utf8))

        let script = try jsonObject(at: folder.appendingPathComponent("script.json"))
        XCTAssertEqual(script["title"] as? String, "Demo video")
        XCTAssertEqual(script["subtitle"] as? String, "About 1 minute")
        let scenes = try XCTUnwrap(script["scenes"] as? [[String: Any]])
        XCTAssertEqual(scenes.count, 5)
        XCTAssertEqual(scenes.compactMap { $0["id"] as? String }, ["title", "step1", "step2", "step3", "end"])
        XCTAssertEqual(scenes.compactMap { $0["kind"] as? String }, ["title", "step", "step", "step", "end"])
        XCTAssertEqual(scenes[0]["heading"] as? String, "Demo video")
        XCTAssertEqual(scenes[0]["narration"] as? String, "Demo video. About 1 minute.")
        XCTAssertEqual(scenes[1]["heading"] as? String, "Open the link.")
        XCTAssertEqual(scenes[1]["narration"] as? String, "Step one. Open the link. Opened in WhatsApp? Copy the link.")
        XCTAssertEqual(scenes[2]["heading"] as? String, "Tap Share now.")
        XCTAssertEqual(scenes[2]["narration"] as? String, "Step two. Tap Share.")
        XCTAssertEqual(scenes[3]["heading"] as? String, "Tap Add.")
        XCTAssertEqual(scenes[4]["heading"] as? String, "That's it!")
        XCTAssertEqual(scenes[4]["narration"] as? String, "That's it! Find the icon.")
    }

    func testPublishRenderWithoutNarratedFileIsRefused() throws {
        XCTAssertThrowsError(try project.publishRender()) { error in
            self.assertRefused(error, "The render did not produce demo-narrated.mp4.")
        }
        let movie = try Data(contentsOf: folder.appendingPathComponent("documentary.mp4"))
        XCTAssertEqual(movie, Data("mp4".utf8))
    }

    func testRestoreBackupBringsBackFilesAndRemovesBackup() throws {
        let fm = FileManager.default
        let storyboardURL = folder.appendingPathComponent("storyboard.json")
        let movieURL = folder.appendingPathComponent("documentary.mp4")
        let backupURL = folder.appendingPathComponent(HowToProject.backupFolderName)
        let originalStoryboard = try Data(contentsOf: storyboardURL)
        let originalMovie = try Data(contentsOf: movieURL)

        try project.setText(stepID: "step1", field: .caption, text: "Changed caption.")
        XCTAssertTrue(project.hasBackup)
        XCTAssertTrue(project.isDirty)

        try fm.removeItem(at: storyboardURL)
        try fm.removeItem(at: movieURL)
        XCTAssertFalse(fm.fileExists(atPath: storyboardURL.path))
        XCTAssertFalse(fm.fileExists(atPath: movieURL.path))

        try project.restoreBackup()

        let restoredStoryboard = try Data(contentsOf: storyboardURL)
        XCTAssertEqual(restoredStoryboard, originalStoryboard)
        let restoredMovie = try Data(contentsOf: movieURL)
        XCTAssertEqual(restoredMovie, originalMovie)
        XCTAssertFalse(fm.fileExists(atPath: backupURL.path))
        XCTAssertFalse(project.hasBackup)
        XCTAssertFalse(project.isDirty)

        let parts = try project.steps()
        XCTAssertEqual(parts[1].caption, "Open the link.")
    }

    func testRestoreWithoutBackupIsRefused() {
        XCTAssertThrowsError(try project.restoreBackup()) { error in
            self.assertRefused(error, "There is nothing to restore.")
        }
        XCTAssertFalse(project.hasBackup)
    }

    func testMissingStoryboardThrowsNoScript() throws {
        try FileManager.default.removeItem(at: folder.appendingPathComponent("storyboard.json"))
        XCTAssertThrowsError(try project.steps()) { error in
            guard let docError = error as? DocEditError, case .noScript = docError else {
                XCTFail("Expected noScript, got \(error)")
                return
            }
        }
    }

    // MARK: - Helpers

    private func makeProject() throws {
        try writeJSON(
            ["kind": "howto", "storyboard": "storyboard.json", "name": "demo"],
            to: folder.appendingPathComponent("howto.json")
        )

        let storyboard: [String: Any] = [
            "name": "demo",
            "assets_dir": "/tmp/assets",
            "url": "x.com",
            "title": [
                "caption": "Demo video",
                "subtitle": "About 1 minute",
                "spoken": "Demo video. About 1 minute.",
                "min_seconds": 4,
            ],
            "steps": [
                [
                    "image": "s1.png",
                    "caption": "Open the link.",
                    "tip": "Opened in WhatsApp? Copy the link.",
                    "spoken": "Step one. Open the link. Opened in WhatsApp? Copy the link.",
                    "min_seconds": 6,
                    "card": true,
                ],
                [
                    "caption": "Tap Share.",
                    "spoken": "Step two. Tap Share.",
                    "min_seconds": 4,
                ],
                [
                    "caption": "Tap Add.",
                    "spoken": "Step three. Tap Add.",
                    "min_seconds": 5,
                ],
            ],
            "end": [
                "headline": "That's it!",
                "caption": "Find the icon.",
                "spoken": "That's it! Find the icon.",
                "min_seconds": 5,
            ],
        ]
        try writeJSON(storyboard, to: folder.appendingPathComponent("storyboard.json"))

        let timeline: [String: Any] = [
            "scenes": [
                ["id": "title", "start": 0.0, "end": 4.5],
                ["id": "step1", "start": 4.5, "end": 12.0],
                ["id": "step2", "start": 12.0, "end": 17.5],
                ["id": "step3", "start": 17.5, "end": 23.0],
                ["id": "end", "start": 23.0, "end": 29.5],
            ],
        ]
        try writeJSON(timeline, to: folder.appendingPathComponent("timeline.json"))

        let script: [String: Any] = [
            "title": "Demo video",
            "subtitle": "About 1 minute",
            "scenes": [
                ["id": "title", "kind": "title", "heading": "Demo video",
                 "narration": "Demo video. About 1 minute."],
            ],
        ]
        try writeJSON(script, to: folder.appendingPathComponent("script.json"))

        try Data("mp4".utf8).write(to: folder.appendingPathComponent("documentary.mp4"))
    }

    private func writeJSON(_ object: Any, to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private func jsonObject(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }

    private func assertRefused(_ error: Error, _ message: String,
                               file: StaticString = #filePath, line: UInt = #line) {
        guard let docError = error as? DocEditError, case .refused(let reason) = docError else {
            XCTFail("Expected a refusal, got \(error)", file: file, line: line)
            return
        }
        XCTAssertEqual(reason, message, file: file, line: line)
    }

    private func assertUnknownScene(_ error: Error, id: String,
                                    file: StaticString = #filePath, line: UInt = #line) {
        guard let docError = error as? DocEditError, case .unknownScene(let sceneID) = docError else {
            XCTFail("Expected an unknown scene, got \(error)", file: file, line: line)
            return
        }
        XCTAssertEqual(sceneID, id, file: file, line: line)
    }
}

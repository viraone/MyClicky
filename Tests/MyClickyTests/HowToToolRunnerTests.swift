import Foundation
import XCTest
@testable import MyClicky

/// Counts renderer calls and can fail on demand. The renderer may run off the
/// main thread, so the counter is marked sendable.
private final class RenderCounter: @unchecked Sendable {
    var calls = 0
    var shouldThrow = false
}

private struct RenderFailure: LocalizedError {
    var errorDescription: String? { "The encoder exploded." }
}

final class HowToToolRunnerTests: XCTestCase {
    private var folder: URL!
    private var project: HowToProject!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("HowToToolRunnerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        folder = root
        try writeFixture()
        project = HowToProject(folder: root)
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
        project = nil
        try super.tearDownWithError()
    }

    // MARK: - Specs

    func testSpecsHaveThreeToolsInOrderWithSchemas() {
        let runner = makeRunner(project: project, counter: RenderCounter())

        XCTAssertEqual(runner.specs.compactMap { $0["name"] as? String },
                       ["get_script", "set_text", "render"])

        for spec in runner.specs {
            let schema = spec["input_schema"] as? [String: Any]
            XCTAssertEqual(schema?["type"] as? String, "object")
            XCTAssertNotNil(schema?["properties"] as? [String: Any])
            XCTAssertNotNil(schema?["required"] as? [String])
        }

        let setText = runner.specs.first { $0["name"] as? String == "set_text" }
        let setTextSchema = setText?["input_schema"] as? [String: Any]
        XCTAssertEqual(setTextSchema?["required"] as? [String], ["step_id", "field", "text"])

        let properties = setTextSchema?["properties"] as? [String: Any]
        let field = properties?["field"] as? [String: Any]
        XCTAssertEqual(field?["type"] as? String, "string")
        XCTAssertEqual(field?["enum"] as? [String],
                       ["spoken", "caption", "tip", "subtitle", "headline"])

        let getScript = runner.specs.first { $0["name"] as? String == "get_script" }
        let getScriptSchema = getScript?["input_schema"] as? [String: Any]
        XCTAssertTrue((getScriptSchema?["required"] as? [String])?.isEmpty == true)
    }

    // MARK: - Reading the script

    func testGetScriptReturnsTheProjectDescription() async {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "get_script", input: [:])

        XCTAssertFalse(outcome.isError)
        XCTAssertEqual(outcome.summary, "Read the script")
        XCTAssertTrue(outcome.text.contains("id=step1"))
    }

    // MARK: - Changing text

    func testSetTextUpdatesTheStoryboardAndReportsTheNewValue() async throws {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "set_text",
                                       input: ["step_id": "step1",
                                               "field": "spoken",
                                               "text": "Step one. Tap the link."])

        XCTAssertFalse(outcome.isError)
        XCTAssertEqual(outcome.summary, "Changed the spoken of step1")
        XCTAssertTrue(outcome.text.contains("The spoken of \"step1\" is now: \"Step one. Tap the link.\"."))
        XCTAssertTrue(outcome.text.contains("Call render when all edits are done."))

        let storyboard = try readStoryboard()
        XCTAssertEqual(part("step1", in: storyboard)?["spoken"] as? String,
                       "Step one. Tap the link.")
    }

    func testSetTextWithoutAFieldIsRejectedAndChangesNothing() async throws {
        let before = try Data(contentsOf: storyboardURL)
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "set_text",
                                       input: ["step_id": "step1", "text": "Step one. Tap the link."])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.text,
                       "set_text needs step_id, field (spoken, caption, tip, subtitle or headline) and text.")
        XCTAssertEqual(outcome.summary, "Bad request")
        XCTAssertEqual(try Data(contentsOf: storyboardURL), before)
    }

    func testSetTextWithAnInvalidFieldIsRejected() async {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "set_text",
                                       input: ["step_id": "step1",
                                               "field": "narration",
                                               "text": "Step one. Tap the link."])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.summary, "Bad request")
    }

    func testSetTextRefusesATipOnTheTitlePart() async {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "set_text",
                                       input: ["step_id": "title",
                                               "field": "tip",
                                               "text": "A tip that does not belong here."])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.summary, "Could not change the text")
        XCTAssertFalse(outcome.text.isEmpty)
    }

    func testSetTextOnAnUnknownStepReportsTheError() async {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "set_text",
                                       input: ["step_id": "step9",
                                               "field": "spoken",
                                               "text": "Step nine. Tap the link."])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.summary, "Could not change the text")
        XCTAssertTrue(outcome.text.contains("Unknown scene id"))
    }

    // MARK: - Rendering

    func testRenderWithoutChangesIsRefusedWithoutCallingTheRenderer() async {
        let counter = RenderCounter()
        let runner = makeRunner(project: project, counter: counter)

        let outcome = await runner.run(name: "render", input: [:])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.text, "Nothing to render: nothing has changed since the last render.")
        XCTAssertEqual(outcome.summary, "Nothing to render")
        XCTAssertEqual(counter.calls, 0)
    }

    func testRenderAfterAnEditCallsTheRendererOnceThenStops() async {
        let counter = RenderCounter()
        let runner = makeRunner(project: project, counter: counter)
        _ = await runner.run(name: "set_text",
                             input: ["step_id": "step1",
                                     "field": "caption",
                                     "text": "Open the link now."])

        let outcome = await runner.run(name: "render", input: [:])

        XCTAssertFalse(outcome.isError)
        XCTAssertEqual(outcome.summary, "Rebuilt the video")
        XCTAssertEqual(outcome.text, "Rebuilt.")
        XCTAssertEqual(counter.calls, 1)

        let again = await runner.run(name: "render", input: [:])

        XCTAssertTrue(again.isError)
        XCTAssertEqual(again.text, "Nothing to render: nothing has changed since the last render.")
        XCTAssertEqual(again.summary, "Nothing to render")
        XCTAssertEqual(counter.calls, 1)
    }

    func testRendererFailureKeepsTheChangeDirtyForARetry() async {
        let counter = RenderCounter()
        counter.shouldThrow = true
        let runner = makeRunner(project: project, counter: counter)
        _ = await runner.run(name: "set_text",
                             input: ["step_id": "step2",
                                     "field": "spoken",
                                     "text": "Step two. Tap Share now."])

        let failed = await runner.run(name: "render", input: [:])

        XCTAssertTrue(failed.isError)
        XCTAssertEqual(failed.summary, "Rendering failed")
        XCTAssertTrue(failed.text.hasPrefix("Rendering failed: "))
        XCTAssertTrue(failed.text.contains("The encoder exploded."))
        XCTAssertEqual(counter.calls, 1)

        counter.shouldThrow = false
        let retried = await runner.run(name: "render", input: [:])

        XCTAssertFalse(retried.isError)
        XCTAssertEqual(retried.summary, "Rebuilt the video")
        XCTAssertEqual(retried.text, "Rebuilt.")
        XCTAssertEqual(counter.calls, 2)
    }

    // MARK: - Unknown tools

    func testUnknownToolIsReported() async {
        let runner = makeRunner(project: project, counter: RenderCounter())

        let outcome = await runner.run(name: "rewind", input: [:])

        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.text, "Unknown tool: rewind")
        XCTAssertEqual(outcome.summary, "Unknown tool")
    }

    // MARK: - Session

    func testSessionForwardsThePromptBackupAndRestore() async throws {
        let original = try XCTUnwrap(part("step1", in: readStoryboard())?["spoken"] as? String)
        let session = HowToEditSession(project: project,
                                       renderer: makeRenderer(counter: RenderCounter()))

        XCTAssertEqual(session.systemPrompt, HowToToolRunner.systemPrompt)
        XCTAssertFalse(session.hasBackup)

        let tools = session.makeTools()
        let outcome = await tools.run(name: "set_text",
                                      input: ["step_id": "step1",
                                              "field": "spoken",
                                              "text": "Step one. Copy the link first."])

        XCTAssertFalse(outcome.isError)
        XCTAssertTrue(session.hasBackup)

        try session.restoreBackup()

        XCTAssertFalse(session.hasBackup)
        XCTAssertEqual(part("step1", in: try readStoryboard())?["spoken"] as? String, original)
    }

    // MARK: - Fixture

    private func writeFixture() throws {
        try writeJSON(["kind": "howto",
                       "storyboard": "storyboard.json",
                       "name": "demo"],
                      to: folder.appendingPathComponent("howto.json"))

        let storyboard: [String: Any] = [
            "name": "demo",
            "assets_dir": "/tmp/assets",
            "title": [
                "caption": "Demo video",
                "subtitle": "About 1 minute",
                "spoken": "Demo video. About 1 minute.",
                "min_seconds": 4,
            ],
            "steps": [
                [
                    "caption": "Open the link.",
                    "tip": "Opened in WhatsApp? Copy the link.",
                    "spoken": "Step one. Open the link. Opened in WhatsApp? Copy the link.",
                    "min_seconds": 6,
                ],
                [
                    "caption": "Tap Share.",
                    "spoken": "Step two. Tap Share.",
                    "min_seconds": 4,
                ],
            ],
            "end": [
                "headline": "That's it!",
                "caption": "Find the icon.",
                "spoken": "That's it! Find the icon.",
                "min_seconds": 5,
            ],
        ]
        try writeJSON(storyboard, to: storyboardURL)

        let timeline: [String: Any] = [
            "scenes": [
                ["id": "title", "start": 0.0, "end": 4.5],
                ["id": "step1", "start": 4.5, "end": 12.0],
                ["id": "step2", "start": 12.0, "end": 17.5],
                ["id": "end", "start": 17.5, "end": 23.0],
            ],
        ]
        try writeJSON(timeline, to: folder.appendingPathComponent("timeline.json"))

        try Data("film".utf8).write(to: folder.appendingPathComponent("documentary.mp4"))
    }

    private func writeJSON(_ object: Any, to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: object,
                                              options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url)
    }

    private var storyboardURL: URL { folder.appendingPathComponent("storyboard.json") }

    private func readStoryboard() throws -> [String: Any] {
        let data = try Data(contentsOf: storyboardURL)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func part(_ id: String, in storyboard: [String: Any]) -> [String: Any]? {
        if id == "title" { return storyboard["title"] as? [String: Any] }
        if id == "end" { return storyboard["end"] as? [String: Any] }
        guard id.hasPrefix("step"),
              let number = Int(id.dropFirst(4)),
              let steps = storyboard["steps"] as? [[String: Any]],
              number >= 1,
              number <= steps.count else { return nil }
        return steps[number - 1]
    }

    private func makeRenderer(counter: RenderCounter,
                              result: String = "Rebuilt.") -> @Sendable (HowToProject) async throws -> String {
        { project in
            counter.calls += 1
            if counter.shouldThrow { throw RenderFailure() }

            // Stand in for the real pipeline: leave the rendered files where
            // the stage step expects them, then publish them like the app does.
            try? Data("narrated".utf8).write(to: project.folder.appendingPathComponent("demo-narrated.mp4"))
            try? Data("silent".utf8).write(to: project.folder.appendingPathComponent("demo.mp4"))
            let work = project.folder.appendingPathComponent("work", isDirectory: true)
            try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            try? project.publishRender()
            return result
        }
    }

    private func makeRunner(project: HowToProject,
                            counter: RenderCounter,
                            result: String = "Rebuilt.") -> HowToToolRunner {
        HowToToolRunner(project: project,
                        renderer: makeRenderer(counter: counter, result: result))
    }
}

import XCTest
@testable import MyClicky

private final class ScriptedHowToClient: AgentModelClient {
    private var replies: [(content: [[String: Any]], stopReason: String)]
    private(set) var systems: [String] = []

    init(_ replies: [(content: [[String: Any]], stopReason: String)]) { self.replies = replies }

    func send(system: String, messages: [[String: Any]], tools: [[String: Any]]) async throws -> (content: [[String: Any]], stopReason: String) {
        systems.append(system)
        return replies.removeFirst()
    }
}

/// The whole chain for a how-to video: chat model, agent loop, storyboard tools, with a scripted stand-in for DeepSeek.
@MainActor
final class HowToChatModelTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("howtochat-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let storyboard: [String: Any] = [
            "name": "demo", "assets_dir": "/tmp/assets", "url": "x.com",
            "title": ["caption": "Demo video", "subtitle": "About 1 minute", "spoken": "Demo video.", "min_seconds": 4],
            "steps": [
                ["image": "s1.png", "caption": "Open the link in Safari.", "tip": "Opened inside WhatsApp or Instagram? Copy the link and paste it into Safari.",
                 "spoken": "Step one. Open the link in Safari. Opened inside WhatsApp or Instagram? Copy the link and paste it into Safari.", "min_seconds": 6, "card": true],
                ["image": "s2.png", "caption": "Tap Share.", "spoken": "Step two. Tap Share.", "min_seconds": 4],
            ],
            "end": ["headline": "That's it!", "caption": "Find the icon.", "spoken": "That's it!", "min_seconds": 5],
        ]
        try JSONSerialization.data(withJSONObject: storyboard).write(to: folder.appendingPathComponent("storyboard.json"))
        try JSONSerialization.data(withJSONObject: ["kind": "howto", "storyboard": "storyboard.json", "name": "demo"]).write(to: folder.appendingPathComponent("howto.json"))
        let timeline: [String: Any] = ["scenes": [
            ["id": "title", "start": 0.0, "end": 4.5], ["id": "step1", "start": 4.5, "end": 12.0],
            ["id": "step2", "start": 12.0, "end": 17.5], ["id": "end", "start": 17.5, "end": 23.0],
        ]]
        try JSONSerialization.data(withJSONObject: timeline).write(to: folder.appendingPathComponent("timeline.json"))
        try Data("old video".utf8).write(to: folder.appendingPathComponent("documentary.mp4"))
        try Data("{}".utf8).write(to: folder.appendingPathComponent("script.json"))
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
    }

    private func storyboardStep(_ index: Int) throws -> [String: Any] {
        let data = try Data(contentsOf: folder.appendingPathComponent("storyboard.json"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap((json["steps"] as? [[String: Any]])?[index])
    }

    func testChatChangesTheSpokenLineAndTipThenRebuildsAndCanRestore() async throws {
        let newTip = "You can also open it any other mobile browser."
        let newSpoken = "Step one. Open the link in Safari. You can also open it any other mobile browser."
        let client = ScriptedHowToClient([
            ([["type": "tool_use", "id": "t1", "name": "set_text", "input": ["step_id": "step1", "field": "spoken", "text": newSpoken]],
              ["type": "tool_use", "id": "t2", "name": "set_text", "input": ["step_id": "step1", "field": "tip", "text": "Should not run."]]], "tool_use"),
            ([["type": "tool_use", "id": "t3", "name": "set_text", "input": ["step_id": "step1", "field": "tip", "text": newTip]]], "tool_use"),
            ([["type": "tool_use", "id": "t4", "name": "render", "input": [String: Any]()]], "tool_use"),
            ([["type": "text", "text": "Done."]], "end_turn"),
        ])
        let folder = self.folder!
        var filmChanged = 0
        let model = DocEditChatModel(
            session: HowToEditSession(project: HowToProject(folder: folder), renderer: { project in
                // What the app does: the tool writes <name>-narrated.mp4, then the project publishes it.
                try Data("new video".utf8).write(to: folder.appendingPathComponent("demo-narrated.mp4"))
                try project.publishRender()
                return "Rebuilt."
            }),
            makeClient: { client },
            onFilmChanged: { filmChanged += 1 }
        )

        model.send("Change the 0:05 part so it says: You can also open it any other mobile browser.")
        for _ in 0..<250 where model.busy { try await Task.sleep(nanoseconds: 20_000_000) }

        XCTAssertNil(model.errorText)
        let step1 = try storyboardStep(0)
        XCTAssertEqual(step1["spoken"] as? String, newSpoken)
        XCTAssertEqual(step1["tip"] as? String, newTip)
        XCTAssertEqual(step1["image"] as? String, "s1.png")        // other keys survive
        XCTAssertEqual(model.messages.last?.text, "Done.")
        XCTAssertEqual(model.messages.last?.steps.count, 3)        // the refused second edit shows no step
        XCTAssertTrue(client.systems[0].contains("id=step1 0:04.5-0:12.0"))
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("documentary.mp4")), "new video")
        XCTAssertTrue(try String(contentsOf: folder.appendingPathComponent("script.json")).contains(newSpoken))
        XCTAssertTrue(model.canRestore)

        model.restoreOriginal()
        XCTAssertTrue(try XCTUnwrap(try storyboardStep(0)["tip"] as? String).hasPrefix("Opened inside WhatsApp"))
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("documentary.mp4")), "old video")
        XCTAssertFalse(model.canRestore)
        XCTAssertEqual(filmChanged, 1)
    }
}

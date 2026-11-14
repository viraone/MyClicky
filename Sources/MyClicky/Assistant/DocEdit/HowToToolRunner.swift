import Foundation

/// The storyboard-editing tools for a Peeky how-to video. Every call goes
/// through the project's own file operations; the runner only turns tool
/// calls into project calls and remembers whether a render is still owed.
final class HowToToolRunner: AgentToolRunning, @unchecked Sendable {
    /// What the model is told before it sees the current part list.
    static let systemPrompt = """
    You edit a how-to video that the user is watching. The video is built from a storyboard: a title part, numbered step parts and an end part. Each part has text shown on screen (a caption, and on some steps a tip) and a spoken line that a narrator voice reads. The part list at the end of this message shows where each part plays in the video right now.

    Rules:
    - The narrator reads only the "spoken" text. The caption and the tip are what people read on screen. They usually say the same thing, so when you change one, change the others to match, one tool call at a time.
    - Use the times the user gives, in minutes:seconds, to find the part.
    - Keep each spoken line short. A part lasts as long as its spoken line plus a moment, and never less than its minimum time. Do not change the step numbers the narrator says (like "Step one.") unless asked.
    - Quote the old text and the new text back to the user.
    - Make all the edits first, then call render once. Rendering takes about a minute. Say so in one sentence before you call render.
    - Make one tool call per step. After a tool answers, read its result before the next step. Never repeat a call that already worked.
    - Change only what was asked. If the request could mean two parts, ask one short question instead of editing.
    - You cannot see or hear the video. Only the part list tells you what is said and shown.
    - Never say something was done unless the tool answered ok. If a tool fails, say what went wrong in plain words.
    - The user can restore the original video with a button, so do not ask permission for edits they asked for.
    - Answer briefly and plainly.
    """

    private let project: HowToProject
    private let renderer: @Sendable (HowToProject) async throws -> String

    /// True once a text edit succeeded and no render has finished since.
    private var dirty = false

    init(project: HowToProject,
         renderer: @escaping @Sendable (HowToProject) async throws -> String) {
        self.project = project
        self.renderer = renderer
    }

    var specs: [[String: Any]] {
        [
            Self.tool(name: "get_script",
                      description: "Returns every part of the video with its id, the on-screen text, the spoken line and where it plays. Use it to read the current state.",
                      properties: [:],
                      requiredFields: []),
            Self.tool(name: "set_text",
                      description: "Changes one piece of text of one part. spoken is what the narrator says. caption and tip are shown on screen. subtitle exists on the title part only, headline on the end part only. An empty tip removes it. The video is rebuilt when you call render.",
                      properties: [
                        "step_id": Self.stringProperty("The id of the part to change."),
                        "field": Self.fieldProperty(),
                        "text": Self.stringProperty("The new text for that field."),
                      ],
                      requiredFields: ["step_id", "field", "text"]),
            Self.tool(name: "render",
                      description: "Rebuilds the video from the storyboard with the narrator. Takes about a minute. Call it once, after all edits.",
                      properties: [:],
                      requiredFields: []),
        ]
    }

    func run(name: String, input: [String: Any]) async -> AgentToolOutcome {
        switch name {
        case "get_script":
            return readScript()
        case "set_text":
            return changeText(input: input)
        case "render":
            return await renderVideo()
        default:
            return AgentToolOutcome(text: "Unknown tool: \(name)",
                                    isError: true,
                                    summary: "Unknown tool")
        }
    }

    // MARK: - Tools

    private func readScript() -> AgentToolOutcome {
        do {
            return AgentToolOutcome(text: try project.describe(), summary: "Read the script")
        } catch {
            return AgentToolOutcome(text: error.localizedDescription,
                                    isError: true,
                                    summary: "Could not read the script")
        }
    }

    private func changeText(input: [String: Any]) -> AgentToolOutcome {
        guard let rawStepID = input["step_id"] as? String,
              let rawField = input["field"] as? String,
              let rawText = input["text"] as? String,
              let field = HowToField(rawValue: rawField) else {
            return badRequest("set_text needs step_id, field (spoken, caption, tip, subtitle or headline) and text.")
        }
        let stepID = rawStepID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stepID.isEmpty else {
            return badRequest("set_text needs step_id, field (spoken, caption, tip, subtitle or headline) and text.")
        }
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try project.setText(stepID: stepID, field: field, text: text)
            dirty = true
            let answer = "The \(field.rawValue) of \"\(stepID)\" is now: \"\(text)\". Call render when all edits are done."
            return AgentToolOutcome(text: answer,
                                    summary: "Changed the \(field.rawValue) of \(stepID)")
        } catch {
            return AgentToolOutcome(text: error.localizedDescription,
                                    isError: true,
                                    summary: "Could not change the text")
        }
    }

    private func renderVideo() async -> AgentToolOutcome {
        guard dirty || project.isDirty else {
            return AgentToolOutcome(text: "Nothing to render: nothing has changed since the last render.",
                                    isError: true,
                                    summary: "Nothing to render")
        }
        do {
            let result = try await renderer(project)
            dirty = false
            return AgentToolOutcome(text: result, summary: "Rebuilt the video")
        } catch {
            return AgentToolOutcome(text: "Rendering failed: \(error.localizedDescription)",
                                    isError: true,
                                    summary: "Rendering failed")
        }
    }

    // MARK: - Input and notes

    private func badRequest(_ text: String) -> AgentToolOutcome {
        AgentToolOutcome(text: text, isError: true, summary: "Bad request")
    }

    // MARK: - Tool specs

    private static func tool(name: String,
                             description: String,
                             properties: [String: Any],
                             requiredFields: [String]) -> [String: Any] {
        let schema: [String: Any] = [
            "type": "object",
            "properties": properties,
            "required": requiredFields,
        ]
        return [
            "name": name,
            "description": description,
            "input_schema": schema,
        ]
    }

    private static func stringProperty(_ description: String) -> [String: Any] {
        ["type": "string", "description": description]
    }

    private static func fieldProperty() -> [String: Any] {
        [
            "type": "string",
            "description": "Which text to change: spoken, caption, tip, subtitle or headline.",
            "enum": ["spoken", "caption", "tip", "subtitle", "headline"],
        ]
    }
}

/// The session for a Peeky how-to video.
struct HowToEditSession: DocEditSession {
    let project: HowToProject
    let renderer: @Sendable (HowToProject) async throws -> String

    var systemPrompt: String { HowToToolRunner.systemPrompt }
    var hasBackup: Bool { project.hasBackup }
    func describe() throws -> String { try project.describe() }
    func restoreBackup() throws { try project.restoreBackup() }
    func makeTools() -> any AgentToolRunning { HowToToolRunner(project: project, renderer: renderer) }
}

import XCTest
@testable import MyClicky

@MainActor
final class AssistantStateTests: XCTestCase {
    func testCodeAcceptsImagesForCloudProviders() {
        withSavedCodeProvider {
            let state = AssistantState()
            state.codeAIProvider = .claude
            XCTAssertTrue(state.codeAcceptsImages)
            state.codeAIProvider = .deepseek
            XCTAssertTrue(state.codeAcceptsImages)
            state.codeAIProvider = .claude
            XCTAssertTrue(state.codeAcceptsImages)
        }
    }

    func testProjectBrowserPreservesNestedAndRootFileDrafts() {
        for path in ["tests/smoke/jobs.smoke.spec.ts", "main.swift"] {
            let state = AssistantState()
            let project = CodeProject(root: URL(fileURLWithPath: "/tmp/PeekyNavigation"),
                                      name: "PeekyNavigation", files: [.init(path: path, text: "original")],
                                      profile: nil, detectedStack: [], skippedFolders: [], skippedFiles: [], truncated: false)
            state.codeProject = project
            state.codeFocusedFile = path
            state.codeDraft = "unsaved edit"
            state.codeLSPHover = "existing hover"
            state.codeLSPCaretOffset = 4
            state.codeFindVisible = true
            state.codeFindQuery = "edit"
            state.logCode(.question, "Keep this conversation")
            var focusCalls = 0
            var documentChanges = 0
            state.onLSPFocusFile = { _, _ in focusCalls += 1 }
            state.onLSPDocumentChange = { _, _ in documentChanges += 1 }

            for _ in 0..<3 {
                state.codeViewerExpanded = true
                state.showCodeFiles()
                XCTAssertTrue(state.codeShowingFiles)
                XCTAssertTrue(state.codeViewerExpanded)
                state.showCodeFiles()
                XCTAssertTrue(state.codeShowingFiles, "root navigation is idempotent")
                XCTAssertEqual(state.codeFocusedFile, path)
                XCTAssertEqual(state.codeDraft, "unsaved edit")

                state.codeFocusedFile = path // The existing file-row action.
                XCTAssertTrue(state.codeShowingFiles, "selecting a file keeps the browser visible")
                XCTAssertEqual(state.codeDraft, "unsaved edit")

                state.toggleCodeFiles()
                XCTAssertFalse(state.codeShowingFiles)
                XCTAssertTrue(state.codeViewerExpanded)
                state.toggleCodeFiles()
                XCTAssertTrue(state.codeShowingFiles)
                XCTAssertTrue(state.codeViewerExpanded)
                XCTAssertEqual(state.codeFocusedFile, path)
                XCTAssertEqual(state.codeDraft, "unsaved edit")
            }
            XCTAssertEqual(state.codeProject, project)
            XCTAssertEqual(state.codeLog.map(\.text), ["Keep this conversation"])
            XCTAssertEqual(state.codeLSPHover, "existing hover")
            XCTAssertEqual(state.codeLSPCaretOffset, 4)
            XCTAssertTrue(state.codeFindVisible)
            XCTAssertEqual(state.codeFindQuery, "edit")
            XCTAssertEqual(focusCalls, 0)
            XCTAssertEqual(documentChanges, 0)
        }
    }

    func testOpeningAnotherFileKeepsTheProjectBrowserVisible() {
        let state = AssistantState()
        state.codeProject = CodeProject(root: URL(fileURLWithPath: "/tmp/PeekyNavigation"),
                                        name: "PeekyNavigation",
                                        files: [.init(path: "a.swift", text: "a"), .init(path: "b.swift", text: "b")],
                                        profile: nil, detectedStack: [], skippedFolders: [], skippedFiles: [], truncated: false)
        state.showCodeFiles()
        state.codeFocusedFile = "a.swift"
        XCTAssertTrue(state.codeShowingFiles)
        state.codeFocusedFile = "b.swift"
        XCTAssertTrue(state.codeShowingFiles)
        XCTAssertEqual(state.codeDraft, "b")
    }

    /// Answer links are cached (they cost a regex scan of the whole project
    /// per name), so they must still follow the code when it changes.
    func testAnswerLinksFollowProjectEdits() {
        let state = AssistantState()
        state.codeProject = CodeProject(root: URL(fileURLWithPath: "/tmp/PeekyLinks"),
                                        name: "PeekyLinks",
                                        files: [.init(path: "a.swift", text: "func greetEveryone() {}\n")],
                                        profile: nil, detectedStack: [], skippedFolders: [], skippedFiles: [], truncated: false)
        let prose = "Call `greetEveryone` first."
        func linked() -> Bool {
            state.codeLinkedProse(prose).runs.contains { $0.link != nil }
        }
        XCTAssertTrue(linked())
        XCTAssertTrue(linked(), "the cached answer must match the fresh one")

        state.codeEdits["a.swift"] = "func farewell() {}\n"
        XCTAssertFalse(linked(), "a saved edit that removes the definition drops the link")

        state.codeEdits = [:]
        XCTAssertTrue(linked())

        state.codeProject = nil
        XCTAssertFalse(linked())
        XCTAssertNil(state.codeXcodeContainer)
    }

    func testProjectDisclosureWithoutAnOpenFile() {
        let state = AssistantState()
        state.showCodeFiles()
        XCTAssertFalse(state.codeShowingFiles)
        state.codeProject = CodeProject(root: URL(fileURLWithPath: "/tmp/PeekyNavigation"),
                                        name: "PeekyNavigation", files: [.init(path: "main.swift", text: "")],
                                        profile: nil, detectedStack: [], skippedFolders: [], skippedFiles: [], truncated: false)
        state.toggleCodeFiles()
        XCTAssertTrue(state.codeShowingFiles)
        state.toggleCodeFiles()
        XCTAssertFalse(state.codeShowingFiles)
        XCTAssertNil(state.codeFocusedFile)
    }

    private func withSavedCodeProvider(_ body: () -> Void) {
        let saved = UserDefaults.standard.string(forKey: AssistantState.codeProviderKey)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: AssistantState.codeProviderKey) }
            else { UserDefaults.standard.removeObject(forKey: AssistantState.codeProviderKey) }
        }
        body()
    }
}

@MainActor
final class HiddenTabsTests: XCTestCase {
    override func setUp() {
        UserDefaults.standard.removeObject(forKey: AssistantState.hiddenTabsKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: AssistantState.hiddenTabsKey)
    }

    func testAllTabsShowByDefaultAndHidingPersists() {
        let state = AssistantState()
        XCTAssertEqual(state.visibleTabs, AssistantTab.allCases)

        state.setTab(.terminal, visible: false)
        state.setTab(.extensions, visible: false)
        XCTAssertFalse(state.isTabVisible(.terminal))
        XCTAssertEqual(state.visibleTabs, [.ask, .captureDictate, .talk, .code, .createImage, .flyerMaker, .documentary])
        XCTAssertEqual(UserDefaults.standard.stringArray(forKey: AssistantState.hiddenTabsKey),
                       ["Extensions", "Terminal"])
        XCTAssertEqual(AssistantState().hiddenTabs, [.terminal, .extensions], "a fresh state remembers the choice")

        state.setTab(.terminal, visible: true)
        XCTAssertTrue(state.isTabVisible(.terminal))
    }

    func testHidingTheCurrentTabMovesToTheFirstVisibleOne() {
        let state = AssistantState()
        state.tab = .code
        state.setTab(.code, visible: false)
        XCTAssertEqual(state.tab, .ask)

        state.setTab(.ask, visible: false)
        state.tab = .captureDictate
        state.setTab(.captureDictate, visible: false)
        XCTAssertEqual(state.tab, .talk)
    }

    func testSwitchingToAHiddenTabStaysPut() {
        let state = AssistantState()
        state.setTab(.talk, visible: false)
        state.setTab(.captureDictate, visible: false)
        state.tab = .code
        state.tab = .talk               // what pressing TALK does
        XCTAssertEqual(state.tab, .code)
        state.tab = .captureDictate     // what a region capture does
        XCTAssertEqual(state.tab, .code)
        state.tab = .ask
        XCTAssertEqual(state.tab, .ask)
    }

    func testTheLastVisibleTabCannotBeHidden() {
        let state = AssistantState()
        for tab in AssistantTab.allCases { state.setTab(tab, visible: false) }
        XCTAssertEqual(state.visibleTabs, [.extensions])
        XCTAssertFalse(state.canHideTab(.extensions))
        XCTAssertTrue(state.canHideTab(.ask), "a hidden tab can always be toggled back on")
        XCTAssertEqual(state.tab, .extensions)
    }

    func testAStaleDefaultHidingEverythingStillShowsAsk() throws {
        let suiteName = "HiddenTabsTests.\(UUID().uuidString)"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { suite.removePersistentDomain(forName: suiteName) }
        suite.set(AssistantTab.allCases.map(\.rawValue) + ["Not A Tab"], forKey: AssistantState.hiddenTabsKey)
        let hidden = AssistantState.loadHiddenTabs(defaults: suite)
        XCTAssertFalse(hidden.contains(.ask))
        XCTAssertEqual(hidden.count, AssistantTab.allCases.count - 1)
    }

    func testTheAskTabIsNowCalledAgent() {
        XCTAssertEqual(AssistantTab.ask.rawValue, "Peeky Agent")
        XCTAssertEqual(AssistantTab.ask.shortName, "Agent")
        XCTAssertEqual(AssistantTab.fromStoredRawValue("Peeky Ask"), .ask)
    }

    func testLegacyAskTabNameStillHidesTheRenamedAgentTab() throws {
        let suiteName = "HiddenTabsTests.\(UUID().uuidString)"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { suite.removePersistentDomain(forName: suiteName) }
        suite.set(["Peeky Ask"], forKey: AssistantState.hiddenTabsKey)
        XCTAssertTrue(AssistantState.loadHiddenTabs(defaults: suite).contains(.ask))
    }
}

@MainActor
final class CodeLSPToggleTests: XCTestCase {
    override func setUp() {
        UserDefaults.standard.removeObject(forKey: "codeLSPEnabled")
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "codeLSPEnabled")
    }

    func testLSPDefaultsToEnabledAndPersistsTheToggle() {
        let state = AssistantState()
        XCTAssertTrue(state.codeLSPEnabled)

        state.codeLSPEnabled = false
        XCTAssertEqual(UserDefaults.standard.object(forKey: "codeLSPEnabled") as? Bool, false)
        XCTAssertFalse(AssistantState().codeLSPEnabled, "a fresh state should remember the choice")
    }

    func testDisabledStatusReadsAsOffWithARestartHint() {
        XCTAssertEqual(CodeLSPStatus.disabled.label, "LSP off")
        XCTAssertTrue(CodeLSPStatus.disabled.detail.contains("click to start"))
        XCTAssertNotEqual(CodeLSPStatus.disabled, .inactive)
    }
}

import XCTest
@testable import ScoutCore

final class BrowserDraftWorkspaceTests: XCTestCase {
    func testSwitchingPreservesEditsIncludingEmptyDraft() {
        var workspace = BrowserDraftWorkspace()
        workspace.select("cover", initial: "Cover")
        workspace.edit("My cover")
        workspace.select("salary", initial: "Salary")
        workspace.edit("")
        workspace.select("cover", initial: "Replacement")
        XCTAssertEqual(workspace.drafts["cover"], "My cover")
        workspace.select("salary", initial: "Replacement")
        XCTAssertEqual(workspace.drafts["salary"], "")
        XCTAssertEqual(workspace.edited, ["cover", "salary"])
    }

    func testResetOnlyCurrentDraft() {
        var workspace = BrowserDraftWorkspace()
        workspace.select("cover", initial: "Cover")
        workspace.edit("Edited cover")
        workspace.select("salary", initial: "Salary")
        workspace.edit("Edited salary")
        workspace.resetCurrent(to: "Salary")
        XCTAssertEqual(workspace.drafts["cover"], "Edited cover")
        XCTAssertEqual(workspace.drafts["salary"], "Salary")
        XCTAssertEqual(workspace.edited, ["cover"])
    }
}

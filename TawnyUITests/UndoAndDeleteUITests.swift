import XCTest

/// Undo Last Commit…, Delete Branch… and Cancel, through their real menus and confirmations.
@MainActor
final class UndoAndDeleteUITests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-TawnyDemo", "mixed", "-TawnyOpenPopoverOnLaunch"] + arguments
        app.launch()
    }

    override func tearDown() {
        app.terminate()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func waitUntilStill(_ element: XCUIElement) {
        var frame = element.frame
        var stillFor = 0
        for _ in 0 ..< 40 where stillFor < 3 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            let now = element.frame
            stillFor = now == frame ? stillFor + 1 : 0
            frame = now
        }
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element)")
        waitUntilStill(element)
        element.hover()
        element.click()
    }

    private func waitForLabel(_ element: XCUIElement, _ text: String) {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 20)
    }

    func testCommitThenUndoBringsTheMessageBack() {
        launch()
        waitForLabel(element("repo-row-track-api"), "4 changed files")
        tap(element("repo-row-track-api"))
        let message = element("commit-message")
        tap(message)
        message.typeText("Oops, a typo")
        tap(element("commit-button"))
        waitForLabel(element("footer"), "Committed to main.")

        tap(element("repo-actions-menu"))
        app.menuItems["Undo Last Commit…"].firstMatch.click()
        let confirm = app.confirmationButton("Undo Commit")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        waitForLabel(element("footer"), "Undid “Oops, a typo”")
        waitForLabel(element("commit-message"), "Oops, a typo")
        waitForLabel(element("repo-row-track-api"), "4 changed files")
    }

    /// The hook would take 30 seconds; Cancel ends it at once and keeps the message.
    func testCancelStopsACommitWaitingForItsHook() {
        launch("-TawnyDemoSlowHook", "YES")
        waitForLabel(element("repo-row-track-api"), "4 changed files")
        tap(element("repo-row-track-api"))
        tap(element("commit-message"))
        element("commit-message").typeText("Never mind")
        tap(element("commit-button"))
        let cancel = element("cancel-action")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertEqual(cancel.label, "Cancel Commit")
        cancel.hover()
        cancel.click()
        waitForLabel(element("footer"), "Cancelled the commit.")
        XCTAssertTrue(element("repo-actions-menu").waitForExistence(timeout: 5), "the More menu is back")
        waitForLabel(element("commit-message"), "Never mind")
        waitForLabel(element("repo-row-track-api"), "4 changed files")
    }

    func testDeleteBranchRefusesUnmergedAndDeletesMerged() {
        launch()
        waitForLabel(element("repo-row-infra"), "in sync")
        tap(element("repo-row-infra"))
        tap(element("branch-button"))
        tap(element("new-branch-button"))
        XCTAssertTrue(element("new-branch-field").waitForExistence(timeout: 5))
        app.typeText("feat/done\r")
        waitForLabel(element("footer"), "Switched to new branch feat/done.")
        tap(element("branch-button"))
        reveal(element("branch-row-main"))
        tap(element("branch-row-main"))
        waitForLabel(element("footer"), "Switched to main.")

        tap(element("branch-button"))
        delete("feat/terraform-v2")
        XCTAssertTrue(element("delete-branch-error").waitForExistence(timeout: 10))
        XCTAssertTrue(element("branch-row-feat/terraform-v2").exists)

        delete("feat/done")
        XCTAssertTrue(element("branch-row-feat/done").waitForNonExistence(timeout: 10))
        waitForLabel(element("footer"), "Deleted feat/done (was ")
    }

    /// Scrolls the popover until the branch shows: infra is last, so its switcher opens partly out of
    /// view. From the branch button, because over the branches it's their own list that scrolls.
    private func reveal(_ row: XCUIElement) {
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(row)")
        waitUntilStill(row)
        for _ in 0 ..< 10 where !row.isHittable {
            element("branch-button").scroll(byDeltaX: 0, deltaY: -40)
            waitUntilStill(row)
        }
    }

    private func delete(_ branch: String) {
        let row = element("branch-row-\(branch)")
        reveal(row)
        row.hover()
        row.rightClick()
        app.menuItems["Delete Branch…"].firstMatch.click()
        let confirm = app.confirmationButton("Delete Branch")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
    }
}

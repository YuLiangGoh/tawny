import Foundation
import TawnyCore
@testable import TawnyFeatures
import TawnyGit
import TawnyTestSupport
import XCTest

/// Undo Last Commit… and Delete Branch… in the popover.
@MainActor
final class UndoAndDeleteTests: XCTestCase {
    private var fixture: GitFixture!

    override func setUp() async throws {
        fixture = try GitFixture()
    }

    override func tearDown() async throws {
        fixture = nil
    }

    private final class StubHost: PopoverHost {
        var confirms = true
        var asked: [String] = []

        func openSettings() {}
        func chooseFolder(title _: String, prompt _: String, message _: String) async -> URL? {
            nil
        }

        func confirmRemove(name _: String) async -> Bool {
            false
        }

        func confirmDiscard(path _: String, movesToTrash _: Bool) async -> Bool {
            false
        }

        func confirmUndoCommit(subject: String) async -> Bool {
            asked.append(subject)
            return confirms
        }

        func confirmDeleteBranch(name: String) async -> Bool {
            asked.append(name)
            return confirms
        }
    }

    private struct Harness {
        let model: PopoverModel
        let id: UUID
        let host: StubHost
    }

    private func makeModel(for repoURL: URL) async throws -> Harness {
        let persistence = RepositoryPersistence(fileURL: fixture.base.appendingPathComponent("repositories.json"))
        try persistence.save([Repository(path: repoURL)])
        let store = RepositoryStore(runner: fixture.runner, persistence: persistence, watchesFiles: false)
        store.loadSaved()
        await store.refreshAll()
        let host = StubHost()
        let model = PopoverModel(store: store, launcher: .inert)
        model.host = host
        let id = try XCTUnwrap(model.items.first).id
        model.toggleExpanded(id)
        return Harness(model: model, id: id, host: host)
    }

    private func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0 ..< 500 {
            if done() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("timed out waiting for \(what)")
    }

    func testUndoPutsTheMessageBackAboveWhatWasTyped() async throws {
        let (_, dir) = try await fixture.makeRemoteAndClone()
        try fixture.write("a\n", to: "a.txt", in: dir)
        try await fixture.commitAll("Add a", in: dir)
        let harness = try await makeModel(for: dir)
        let (model, id) = (harness.model, harness.id)
        model.setMessage("Typed already", for: id)
        model.setTab(.history, for: id)

        harness.host.confirms = false
        model.undoLastCommit(id)
        try await wait("the question") { harness.host.asked == ["Add a"] }
        XCTAssertEqual(model.item(id)?.snapshot.ahead, 1, "cancelled: nothing changed")

        harness.host.confirms = true
        model.undoLastCommit(id)
        try await wait("undo") { model.item(id)?.snapshot.ahead == 0 && model.pending[id] == nil }
        XCTAssertEqual(model.draft(id).message, "Add a\n\nTyped already")
        XCTAssertEqual(model.draft(id).tab, .changes)
        XCTAssertEqual(model.item(id)?.snapshot.status?.changes.map(\.path), ["a.txt"])
        XCTAssertEqual(model.footerMessage?.text, "Undid “Add a”. Its changes are uncommitted again.")
        let item = try XCTUnwrap(model.item(id))
        XCTAssertFalse(model.canUndoCommit(item), "everything left is on the remote")
    }

    func testUndoSaysWhyItRefuses() async throws {
        // No upstream, so the menu offers it, but it's the first commit.
        let harness = try await makeModel(for: fixture.makeRepo())
        let (model, id) = (harness.model, harness.id)
        model.undoLastCommit(id)
        try await wait("the refusal") { model.undoErrors[id] != nil }
        XCTAssertEqual(model.undoErrors[id]?.kind, .cannotUndoCommit(.firstCommit))
        XCTAssertEqual(harness.host.asked, [], "refused before asking")
        model.dismissUndoError(id)
        XCTAssertNil(model.undoErrors[id])
    }

    func testDeleteBranchKeepsTheSwitcherOpen() async throws {
        let dir = try await fixture.makeRepo()
        try await fixture.git(["branch", "done"], in: dir)
        try await fixture.git(["switch", "-q", "-c", "wip"], in: dir)
        try fixture.write("w\n", to: "w.txt", in: dir)
        try await fixture.commitAll("WIP", in: dir)
        try await fixture.git(["switch", "-q", "main"], in: dir)
        let harness = try await makeModel(for: dir)
        let (model, id) = (harness.model, harness.id)
        model.openBranchSwitcher(id)
        await model.loadBranches(id)
        let item = try XCTUnwrap(model.item(id))
        let branches = model.filteredBranches(id)
        let current = try XCTUnwrap(branches.first { $0.name == "main" })
        XCTAssertFalse(model.canDeleteBranch(current, in: item))

        let wip = try XCTUnwrap(branches.first { $0.name == "wip" })
        model.deleteBranch(id, wip)
        try await wait("the refusal") { model.deleteBranchError != nil && model.pending[id] == nil }
        XCTAssertEqual(model.deleteBranchError?.error.kind, .branchNotMerged)

        let done = try XCTUnwrap(branches.first { $0.name == "done" })
        model.deleteBranch(id, done)
        try await wait("delete") { model.filteredBranches(id).count == 2 && model.pending[id] == nil }
        XCTAssertNil(model.deleteBranchError)
        XCTAssertTrue(model.isBranchSwitcherOpen(id))
        XCTAssertEqual(harness.host.asked, ["wip", "done"])
        XCTAssertTrue(model.footerMessage?.text.hasPrefix("Deleted done (was ") == true)
    }

    /// Cancel during Commit & Push's commit: neither half happens, and the message stays.
    func testCancelCommitAndPush() async throws {
        let (_, dir) = try await fixture.makeRemoteAndClone()
        let started = fixture.base.appendingPathComponent("started")
        let hook = dir.appendingPathComponent(".git/hooks/pre-commit")
        try "#!/bin/sh\ntouch '\(started.path)'; sleep 30\n".write(to: hook, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
        try fixture.write("a\n", to: "a.txt", in: dir)
        let harness = try await makeModel(for: dir)
        let (model, id) = (harness.model, harness.id)
        model.setMessage("Add a", for: id)
        model.commit(id, andPush: true)
        try await wait("the hook") { FileManager.default.fileExists(atPath: started.path) }
        XCTAssertEqual(try model.cancellableAction(XCTUnwrap(model.item(id))), .commit)

        model.cancel(id)
        XCTAssertTrue(try model.isCancelling(XCTUnwrap(model.item(id))))
        try await wait("cancel") { model.pending[id] == nil }
        XCTAssertEqual(model.draft(id).message, "Add a")
        XCTAssertEqual(model.item(id)?.snapshot.ahead, 0)
        XCTAssertNil(model.failures[id])
        XCTAssertEqual(model.footerMessage?.text, "Cancelled the commit. Your message is still here.")
        XCTAssertFalse(try model.isCancelling(XCTUnwrap(model.item(id))))
    }
}

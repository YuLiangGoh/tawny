import Foundation
@testable import TawnyGit
import TawnyTestSupport
import XCTest

/// Undo Last Commit and Delete Branch.
final class GitRepositoryUndoTests: XCTestCase {
    private var fixture: GitFixture!

    override func setUpWithError() throws {
        fixture = try GitFixture()
    }

    override func tearDown() {
        fixture = nil
    }

    private func head(_ dir: URL) async throws -> String {
        try await fixture.git(["rev-parse", "HEAD"], in: dir)
    }

    func testUndoKeepsEveryChangeAndReturnsTheMessage() async throws {
        let (_, dir) = try await fixture.makeRemoteAndClone()
        let before = try await head(dir)
        try fixture.write("# changed\n", to: "README.md", in: dir)
        try fixture.write("new\n", to: "new.txt", in: dir)
        try await fixture.git(["add", "-A"], in: dir)
        try await fixture.git(["commit", "-q", "-m", "Add new", "-m", "Because it was missing."], in: dir)
        try fixture.write("later\n", to: "later.txt", in: dir)

        let repo = try await fixture.open(dir)
        let commit = try await repo.undoableCommit()
        XCTAssertEqual(commit.subject, "Add new")
        let message = try await repo.undoLastCommit(commit.hash)

        XCTAssertEqual(message, "Add new\n\nBecause it was missing.")
        let after = try await head(dir)
        XCTAssertEqual(after, before)
        let changes = try await repo.status().changes
        XCTAssertEqual(Set(changes.map(\.path)), ["README.md", "new.txt", "later.txt"])
        XCTAssertEqual(try fixture.read("README.md", in: dir), "# changed\n")
        XCTAssertEqual(try fixture.read("new.txt", in: dir), "new\n")
    }

    func testRefusesPushedCommitsEvenUnderAnotherBranchName() async throws {
        let (_, dir) = try await fixture.makeRemoteAndClone()
        let repo = try await fixture.open(dir)
        try fixture.write("a\n", to: "a.txt", in: dir)
        try await fixture.commitAll("Add a", in: dir)
        let commit = try await repo.undoableCommit()
        try await fixture.git(["push", "-q", "origin", "HEAD:refs/heads/elsewhere"], in: dir)

        await assertGitError(.cannotUndoCommit(.pushed)) { try await repo.undoLastCommit(commit.hash) }
        let after = try await head(dir)
        XCTAssertEqual(after, commit.hash)
    }

    func testRefusesFirstCommitMergeAndACommitThatIsNoLongerLast() async throws {
        let dir = try await fixture.makeRepo()
        let repo = try await fixture.open(dir)
        await assertGitError(.cannotUndoCommit(.firstCommit)) { try await repo.undoableCommit() }

        try fixture.write("a\n", to: "a.txt", in: dir)
        try await fixture.commitAll("Add a", in: dir)
        let agreed = try await repo.undoableCommit().hash
        try fixture.write("b\n", to: "b.txt", in: dir)
        try await fixture.commitAll("Add b", in: dir)
        await assertGitError(.cannotUndoCommit(.moved)) { try await repo.undoLastCommit(agreed) }

        try await fixture.git(["switch", "-q", "-c", "side", "HEAD~1"], in: dir)
        try fixture.write("c\n", to: "c.txt", in: dir)
        try await fixture.commitAll("Add c", in: dir)
        try await fixture.git(["switch", "-q", "main"], in: dir)
        try await fixture.git(["merge", "-q", "--no-edit", "side"], in: dir)
        await assertGitError(.cannotUndoCommit(.merge)) { try await repo.undoableCommit() }
    }

    private func local(_ name: String, in repo: GitRepository) async throws -> Branch {
        let branches = try await repo.branches()
        return try XCTUnwrap(branches.first { $0.name == name })
    }

    func testDeletesAMergedBranchAndRefusesTheRest() async throws {
        let dir = try await fixture.makeRepo()
        let repo = try await fixture.open(dir)
        for name in ["merged", "unmerged", "elsewhere"] {
            try await fixture.git(["branch", name], in: dir)
        }
        let merged = try await local("merged", in: repo)
        let expected = try await fixture.git(["rev-parse", "--short", "merged"], in: dir)
        let tip = try await repo.deleteBranch(merged)
        XCTAssertEqual(tip, expected)
        // Gone already: not mistaken for a missing remote repository.
        await assertGitError(.branchNotFound) { try await repo.deleteBranch(merged) }

        try await fixture.git(["switch", "-q", "unmerged"], in: dir)
        try fixture.write("u\n", to: "u.txt", in: dir)
        try await fixture.commitAll("Only here", in: dir)
        try await fixture.git(["switch", "-q", "main"], in: dir)
        let unmerged = try await local("unmerged", in: repo)
        await assertGitError(.branchNotMerged) { try await repo.deleteBranch(unmerged) }

        try await fixture.git(["worktree", "add", "-q", fixture.url("tree").path, "elsewhere"], in: dir)
        let elsewhere = try await local("elsewhere", in: repo)
        await assertGitError(.branchInUse) { try await repo.deleteBranch(elsewhere) }

        let left = try await repo.branches().map(\.name)
        XCTAssertEqual(Set(left), ["main", "unmerged", "elsewhere"])
    }
}

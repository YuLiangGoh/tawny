import Foundation
@testable import TawnyGit
import TawnyTestSupport
import XCTest

/// The Cancel button: what it stops, and what it leaves to finish.
final class GitInterruptTests: XCTestCase {
    private var fixture: GitFixture!

    override func setUpWithError() throws {
        fixture = try GitFixture()
    }

    override func tearDown() {
        fixture = nil
    }

    private func script(_ path: String, _ body: String) throws -> URL {
        let url = fixture.base.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// Hooks and helpers write this file when they start, so tests cancel at a known point.
    private var started: URL {
        fixture.base.appendingPathComponent("started")
    }

    private func waitUntilStarted() async throws {
        for _ in 0 ..< 500 {
            if FileManager.default.fileExists(atPath: started.path) {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("never started")
    }

    private func head(_ dir: URL) async throws -> String {
        try await fixture.git(["rev-parse", "HEAD"], in: dir)
    }

    func testCancelsACommitDuringItsHook() async throws {
        let dir = try await fixture.makeRepo()
        _ = try script("repo/.git/hooks/pre-commit", "touch '\(started.path)'; sleep 30")
        try fixture.write("a\n", to: "a.txt", in: dir)
        let before = try await head(dir)
        let repo = try await fixture.open(dir)
        let interrupt = GitInterrupt()
        let commit = Task { try await repo.commit(message: "Add a", paths: ["a.txt"], interrupt: interrupt) }
        try await waitUntilStarted()
        interrupt.request()
        await assertGitError(.cancelled) { try await commit.value }
        let after = try await head(dir)
        XCTAssertEqual(after, before)
        XCTAssertFalse(fixture.exists(".git/index.lock", in: dir))
        let paths = try await repo.status().changes.map(\.path)
        XCTAssertEqual(paths, ["a.txt"])
    }

    func testACommitCancelledTooLateIsReportedAsMade() async throws {
        let dir = try await fixture.makeRepo()
        _ = try script("repo/.git/hooks/post-commit", "touch '\(started.path)'; sleep 30")
        try fixture.write("a\n", to: "a.txt", in: dir)
        let repo = try await fixture.open(dir)
        let interrupt = GitInterrupt()
        let commit = Task { try await repo.commit(message: "Add a", paths: ["a.txt"], interrupt: interrupt) }
        try await waitUntilStarted()
        interrupt.request()
        let hash = try await commit.value
        let after = try await head(dir)
        XCTAssertEqual(hash, after)
        let clean = try await repo.status().changes.isEmpty
        XCTAssertTrue(clean)
    }

    func testCancelledBeforeItStartsNeverPushes() async throws {
        let (remote, clone) = try await fixture.makeRemoteAndClone()
        try fixture.write("a\n", to: "a.txt", in: clone)
        try await fixture.commitAll("Add a", in: clone)
        let before = try await fixture.git(["rev-parse", "main"], in: remote)
        let repo = try await fixture.open(clone)
        let interrupt = GitInterrupt()
        interrupt.request()
        await assertGitError(.cancelled) { try await repo.push(interrupt: interrupt) }
        let after = try await fixture.git(["rev-parse", "main"], in: remote)
        XCTAssertEqual(after, before)
    }

    /// A clone that's one commit behind.
    private func behindClone() async throws -> URL {
        let (remote, clone) = try await fixture.makeRemoteAndClone()
        let teammate = try await fixture.makeTeammate(of: remote)
        try fixture.write("t\n", to: "t.txt", in: teammate)
        try await fixture.commitAll("Teammate", in: teammate)
        try await fixture.git(["push", "-q"], in: teammate)
        return clone
    }

    func testCancelsAPullWhileItDownloads() async throws {
        let clone = try await behindClone()
        let slow = try script("slow-upload", "touch '\(started.path)'; sleep 30")
        try await fixture.git(["config", "remote.origin.uploadpack", slow.path], in: clone)
        let before = try await head(clone)
        let repo = try await fixture.open(clone)
        let interrupt = GitInterrupt()
        let pull = Task { try await repo.pull(interrupt: interrupt) }
        try await waitUntilStarted()
        interrupt.request()
        await assertGitError(.cancelled) { try await pull.value }
        let after = try await head(clone)
        XCTAssertEqual(after, before)
        XCTAssertFalse(fixture.exists("t.txt", in: clone))
    }

    func testAPullThatIsAlreadyMergingFinishes() async throws {
        let clone = try await behindClone()
        _ = try script("clone/.git/hooks/post-merge", "touch '\(started.path)'; sleep 1")
        let repo = try await fixture.open(clone)
        let interrupt = GitInterrupt()
        let pull = Task { try await repo.pull(interrupt: interrupt) }
        try await waitUntilStarted()
        interrupt.request()
        try await pull.value
        XCTAssertTrue(fixture.exists("t.txt", in: clone))
    }

    func testReadsASubcommandFromProcessArguments() {
        var buffer = withUnsafeBytes(of: Int32(3)) { Array($0) }
        buffer += Array("/usr/bin/git".utf8) + [0, 0, 0, 0]
        buffer += Array("git".utf8) + [0] + Array("fetch".utf8) + [0] + Array("--prune".utf8) + [0]
        XCTAssertEqual(ProcessArguments.parse(buffer), "fetch")
        XCTAssertNil(ProcessArguments.parse([1, 0]))
    }
}

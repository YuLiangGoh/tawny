import Foundation
@testable import TawnyGit
import TawnyTestSupport
import XCTest

/// The login shell's `PATH` for hooks, and hooks found and given time wherever they live.
final class ShellPathTests: XCTestCase {
    private var fixture: GitFixture!

    override func setUpWithError() throws {
        fixture = try GitFixture()
    }

    override func tearDown() {
        fixture = nil
    }

    private func script(_ name: String, _ body: String) throws -> URL {
        let url = fixture.base.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// Runs git as Finder would start Tawny: with macOS's bare `PATH`.
    private func finderRunner(shellPath: ShellPath?) -> GitRunner {
        var env = fixture.runner.baseEnvironment
        env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        return GitRunner(executableURL: fixture.runner.executableURL, baseEnvironment: env, shellPath: shellPath)
    }

    func testReadsThePathPastWhatTheShellPrints() async throws {
        let shell = try script("shell", "echo Welcome back; PATH=/tools/bin:/usr/bin; export PATH; eval \"$2\"; echo Bye")
        let path = ShellPath(shell: shell, environment: [:])
        await path.wait()
        XCTAssertEqual(
            path.merged(with: "/usr/bin:/bin"),
            "/tools/bin:/usr/bin:/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin"
        )
    }

    func testFallsBackWhenTheShellFailsOrHangs() async throws {
        let expected = "/usr/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin"
        let failing = try ShellPath(shell: script("failing", "exit 1"), environment: [:])
        await failing.wait()
        XCTAssertEqual(failing.merged(with: "/usr/bin"), expected)

        let start = ContinuousClock.now
        let hanging = try ShellPath(shell: script("hanging", "sleep 30"), environment: [:], timeout: .milliseconds(300))
        await hanging.wait()
        XCTAssertEqual(hanging.merged(with: "/usr/bin"), expected)
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(4))
    }

    func testHookFindsAProgramOnlyTheShellKnows() async throws {
        let dir = try await fixture.makeRepo()
        _ = try script("tools/tawny-lint", "exit 0")
        _ = try script("repo/.git/hooks/pre-commit", "tawny-lint")
        try fixture.write("a\n", to: "a.txt", in: dir)

        let bare = try await GitRepository.open(at: dir, runner: finderRunner(shellPath: nil))
        await assertGitError(.hookFailed) { try await bare.commit(message: "Add a", paths: ["a.txt"]) }

        let tools = fixture.base.appendingPathComponent("tools").path
        let shell = try script("shell", "PATH=\(tools):$PATH; export PATH; eval \"$2\"")
        let repo = try await GitRepository.open(at: dir, runner: finderRunner(shellPath: ShellPath(shell: shell)))
        try await repo.commit(message: "Add a", paths: ["a.txt"])
        let subject = try await fixture.git(["log", "-1", "--format=%s"], in: dir)
        XCTAssertEqual(subject, "Add a")
    }

    /// Husky keeps its hooks in the repository and points `core.hooksPath` at them.
    func testNamesAHookInACustomFolderAndInAWorktree() async throws {
        let dir = try await fixture.makeRepo()
        _ = try script("repo/.husky/pre-commit", "echo 'lint: 3 problems'; exit 1")
        try await fixture.git(["config", "core.hooksPath", ".husky"], in: dir)
        try fixture.write("a\n", to: "a.txt", in: dir)
        let repo = try await fixture.open(dir)
        await assertGitError(.hookFailed) { try await repo.commit(message: "Add a", paths: ["a.txt"]) }

        try await fixture.git(["config", "--unset", "core.hooksPath"], in: dir)
        _ = try script("repo/.git/hooks/pre-commit", "exit 1")
        let tree = fixture.url("tree")
        try await fixture.git(["worktree", "add", "-q", "-b", "side", tree.path], in: dir)
        let found = try await fixture.open(tree).hookExists("pre-commit")
        XCTAssertTrue(found)
        let missing = try await fixture.open(tree).hookExists("pre-push")
        XCTAssertFalse(missing)
    }

    func testPrePushHookFailureIsNamed() async throws {
        let (_, clone) = try await fixture.makeRemoteAndClone()
        _ = try script("clone/.git/hooks/pre-push", "echo 'tests failed'; exit 1")
        try fixture.write("a\n", to: "a.txt", in: clone)
        try await fixture.git(["add", "-A"], in: clone)
        try await fixture.git(["commit", "-q", "-m", "Add a"], in: clone)
        let repo = try await fixture.open(clone)
        await assertGitError(.hookFailed) { try await repo.push() }
    }

    /// An interactive shell ignores SIGTERM, as a hook can; the call must still come back.
    func testStopsAProgramThatIgnoresTermination() async throws {
        let stubborn = try script("stubborn", "trap '' TERM; while :; do sleep 0.2; done")
        let start = ContinuousClock.now
        do {
            _ = try await GitRunner(executableURL: stubborn).run([], timeout: .milliseconds(300))
            XCTFail("Expected a timeout")
        } catch GitRunnerError.timedOut {}
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(9))
    }
}

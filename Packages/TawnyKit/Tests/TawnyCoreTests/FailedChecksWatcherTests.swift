import Foundation
@testable import TawnyCore
import XCTest

/// When failed checks are news, and when Tawny asks the forge for them.
@MainActor
final class FailedChecksWatcherTests: XCTestCase {
    private struct Online: FetchConditions {
        var allowsBackgroundFetch = true
    }

    private let clock = TestClock()
    private let id = UUID()
    private let web = ForgeRepository(kind: .github, path: "acme/web", webURL: URL(string: "https://github.com/acme/web")!)
    private var failures: [FailedChecks] = []

    private func makeWatcher(conditions: FetchConditions = Online(), interval: Duration = .seconds(60)) -> FailedChecksWatcher {
        let watcher = FailedChecksWatcher(interval: interval, conditions: conditions, now: { [clock] in clock.now })
        watcher.onFailed = { [weak self] in self?.failures.append($0) }
        return watcher
    }

    private func lookup(_ checks: PullRequest.Checks, number: Int = 7, state: PullRequest.State = .open) -> ForgeLookup {
        .pullRequest(PullRequest(
            number: number, title: "Add login", url: web.webURL.appendingPathComponent("pull/\(number)"), state: state,
            checks: checks
        ))
    }

    private func answer(_ watcher: FailedChecksWatcher, _ lookup: ForgeLookup, branch: String = "feat/login") {
        watcher.answered(id, target: PullRequestTarget(repository: web, branch: branch), lookup: lookup)
    }

    func testReportsEachFailureOnce() {
        let watcher = makeWatcher()
        answer(watcher, lookup(.running))
        answer(watcher, lookup(.failing))
        answer(watcher, lookup(.failing))
        XCTAssertEqual(failures.map(\.body), ["Checks failed on #7: Add login"])
        // Pushed a fix that failed, too.
        answer(watcher, lookup(.running))
        answer(watcher, lookup(.failing))
        XCTAssertEqual(failures.count, 2)
    }

    func testOldFailuresAreNotNews() {
        let watcher = makeWatcher()
        answer(watcher, lookup(.failing))
        XCTAssertEqual(failures, [], "the first answer, at launch")
        answer(watcher, lookup(.failing, number: 9), branch: "feat/other")
        XCTAssertEqual(failures, [], "switched to a branch that was failing already")
        answer(watcher, lookup(.running), branch: "feat/other")
        answer(watcher, lookup(.failing, state: .merged), branch: "feat/other")
        XCTAssertEqual(failures, [], "merged: no longer worked on")
    }

    func testAPullRequestOpenedSinceTheLastAnswerCounts() {
        let watcher = makeWatcher()
        answer(watcher, .none(isDefaultBranch: false))
        answer(watcher, lookup(.failing))
        XCTAssertEqual(failures.count, 1)
    }

    func testAsksOnlyWhileChecksRunOrAfterAPush() {
        let watcher = makeWatcher()
        answer(watcher, lookup(.passing))
        XCTAssertEqual(watcher.due(), [])
        watcher.pushed(id)
        XCTAssertEqual(watcher.due(), [id])
        clock += FailedChecksWatcher.afterPush
        XCTAssertEqual(watcher.due(), [])

        answer(watcher, lookup(.running))
        clock += 60 * 60
        answer(watcher, lookup(.running))
        XCTAssertEqual(watcher.due(), [id])
        clock += 60 * 60
        XCTAssertEqual(watcher.due(), [], "stuck for two hours")
        watcher.forget(id)
        XCTAssertEqual(watcher.due(), [])
    }

    /// Through the store, with the timer: running, then failing, without anyone asking.
    func testTheStoreFollowsRunningChecksWhileOn() async throws {
        let answers = Answers([lookup(.running), lookup(.failing)])
        let forge = FakeForge { _, _ in answers.next() }
        let watcher = makeWatcher(interval: .milliseconds(20))
        let web = web
        let store = PullRequestStore(
            client: forge,
            tokens: ForgeTokenProvider(
                cli: CLITokenReader(directories: [], isExecutable: { _ in false }, run: { _, _ in nil }),
                store: InMemoryTokenStore(["github.com": "token"])
            ),
            now: { [clock] in clock.now },
            failedChecks: watcher,
            target: { _, _ in PullRequestTarget(repository: web, branch: "feat/login") }
        )
        store.accounts = [.cloud(.github)]
        await store.refresh([id])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(forge.lookups.count, 1, "off: asks nothing of its own")

        watcher.isOn = true
        for _ in 0 ..< 300 where failures.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(failures.map(\.repositoryID), [id])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(forge.lookups.count, 2, "failed: nothing left to wait for")
        watcher.isOn = false
    }

    /// Gives each answer in turn, then repeats the last.
    private final class Answers: @unchecked Sendable {
        private let lock = NSLock()
        private var left: [ForgeLookup]

        init(_ answers: [ForgeLookup]) {
            left = answers
        }

        func next() -> ForgeLookup {
            lock.withLock { left.count > 1 ? left.removeFirst() : left[0] }
        }
    }
}

import Foundation

/// A pull request whose checks just failed.
public struct FailedChecks: Sendable, Equatable {
    public var repositoryID: UUID
    public var kind: ForgeKind
    public var request: PullRequest

    public init(repositoryID: UUID, kind: ForgeKind, request: PullRequest) {
        self.repositoryID = repositoryID
        self.kind = kind
        self.request = request
    }

    /// "Checks failed on #128: Add rate limits"
    public var body: String {
        "Checks failed on \(kind.numberPrefix)\(request.number): \(request.title)"
    }
}

/// Notices when the checks of a current branch's pull request start failing, for notifications.
///
/// While it's on, a pull request is asked about every minute, but only when there's something to wait for:
/// its checks are running, or the branch was just pushed. Off, it asks nothing of its own.
@MainActor
public final class FailedChecksWatcher {
    /// Called once each time checks go from anything else to failing. Never for the first answer about a
    /// branch: those checks may have failed days ago.
    public var onFailed: (@MainActor (FailedChecks) -> Void)?

    public var isOn = false {
        didSet {
            if isOn != oldValue {
                restart()
            }
        }
    }

    /// Checks still running after this long are probably stuck: back to asking with each auto-fetch round.
    static let longestRun: TimeInterval = 2 * 60 * 60
    /// The forge takes a moment after a push to list the new commit's checks.
    static let afterPush: TimeInterval = 5 * 60

    private struct Seen {
        var target: PullRequestTarget
        /// The pull request's number while its checks fail.
        var failing: Int?
        var runningSince: Date?
    }

    private var seen: [UUID: Seen] = [:]
    private var pushedAt: [UUID: Date] = [:]
    private var loop: Task<Void, Never>?
    private let interval: Duration
    private let conditions: FetchConditions
    private let now: @Sendable () -> Date
    var refresh: (@MainActor ([UUID]) async -> Void)?

    init(
        interval: Duration = .seconds(60),
        conditions: FetchConditions = SystemFetchConditions(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.interval = interval
        self.conditions = conditions
        self.now = now
    }

    /// The branch was pushed: its checks are about to start again.
    public func pushed(_ id: UUID) {
        pushedAt[id] = now()
        seen[id]?.runningSince = nil
    }

    func answered(_ id: UUID, target: PullRequestTarget, lookup: ForgeLookup) {
        let before = seen[id].flatMap { $0.target == target ? $0 : nil }
        var after = Seen(target: target)
        guard case let .pullRequest(request) = lookup, request.isActive else {
            seen[id] = after
            return
        }
        if request.checks == .running {
            after.runningSince = before?.runningSince ?? now()
        }
        if request.checks == .failing {
            after.failing = request.number
        }
        seen[id] = after
        if let before, let number = after.failing, before.failing != number {
            onFailed?(FailedChecks(repositoryID: id, kind: target.repository.kind, request: request))
        }
    }

    func forget(_ id: UUID) {
        seen[id] = nil
        pushedAt[id] = nil
    }

    /// The repositories worth asking about now.
    func due() -> [UUID] {
        let date = now()
        pushedAt = pushedAt.filter { date.timeIntervalSince($0.value) < Self.afterPush }
        let running = seen.filter { $0.value.runningSince.map { date.timeIntervalSince($0) < Self.longestRun } ?? false }
        return Array(Set(running.keys).union(pushedAt.keys))
    }

    private func restart() {
        loop?.cancel()
        loop = nil
        guard isOn else { return }
        let interval = interval
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await check()
            }
        }
    }

    private func check() async {
        guard conditions.allowsBackgroundFetch else { return }
        let ids = due()
        if !ids.isEmpty {
            await refresh?(ids)
        }
    }
}

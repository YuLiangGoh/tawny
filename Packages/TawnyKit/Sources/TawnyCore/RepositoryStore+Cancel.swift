import Foundation
import TawnyGit

public extension RepositoryStore {
    /// Cancels what the repository is running, if it can be. The action then ends with `.cancelled`,
    /// or finishes as usual when it's past the point where stopping is safe.
    func cancel(_ id: UUID) {
        guard let interrupt = interrupts[id] else { return }
        update(id) { $0.isCancelling = true }
        interrupt.request()
    }
}

extension RepositoryStore {
    /// `perform`, with a Cancel for as long as it runs.
    func performCancellable<T: Sendable>(
        _ action: RepoAction,
        on id: UUID,
        _ body: @escaping @Sendable (GitRepository, GitInterrupt) async throws -> T
    ) async throws(GitError) -> T {
        let interrupt = GitInterrupt()
        interrupts[id] = interrupt
        defer {
            // Another action may have queued behind this one, with its own.
            if interrupts[id] === interrupt {
                interrupts[id] = nil
                update(id) { $0.isCancelling = false }
            }
        }
        return try await perform(action, on: id) { try await body($0, interrupt) }
    }
}

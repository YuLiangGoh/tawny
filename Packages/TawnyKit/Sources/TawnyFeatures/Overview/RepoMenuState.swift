import TawnyCore
import TawnyGit

/// Which row menu items apply.
struct RepoMenuState {
    let item: RepoItem
    let problem: RepoProblem?

    private var isBlocked: Bool {
        item.snapshot.busyAction != nil || item.snapshot.isChecking || item.snapshot.refreshError != nil
    }

    var canFetch: Bool {
        !isBlocked
    }

    var canPull: Bool {
        !isBlocked && item.snapshot.behind > 0
    }

    /// Something to push, or a branch to publish.
    var canPush: Bool {
        !isBlocked && (item.snapshot.ahead > 0 || item.snapshot.status?.branch.canPublish == true)
    }

    var isUnavailable: Bool {
        problem == .unavailable
    }
}

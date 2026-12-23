import Foundation

/// Undo Last Commit and Delete Branch: both leave nothing lost that Git can't bring back.
public extension GitRepository {
    /// The commit Undo Last Commit would take back.
    ///
    /// - Throws: `.cannotUndoCommit` when it's on a remote already (others may have it), is a merge, or
    ///   is the first commit; `.operationInProgress` during a merge, rebase, cherry-pick, revert or bisect.
    func undoableCommit() async throws -> Commit {
        let command = ["reset", "--soft", "HEAD~1"]
        if let operation = operationInProgress() {
            throw GitError(kind: .operationInProgress(operation), command: command)
        }
        guard let commit = try await history(limit: 1).commits.first, !commit.parents.isEmpty else {
            throw GitError(kind: .cannotUndoCommit(.firstCommit), command: command)
        }
        if commit.isMerge {
            throw GitError(kind: .cannotUndoCommit(.merge), command: command)
        }
        // Any remote branch, not only the upstream: it may have been pushed under another name.
        let local = try await git(["rev-list", "-n", "1", commit.hash, "--not", "--remotes"])
        if local.output.trimmed != commit.hash {
            throw GitError(kind: .cannotUndoCommit(.pushed), command: command)
        }
        return commit
    }

    /// Takes back the last commit: its changes are uncommitted again, and no file on disk is touched.
    ///
    /// - Parameter hash: The commit the user agreed to undo. If `HEAD` has moved since, nothing happens.
    /// - Returns: The commit's whole message, to put back in the commit field.
    func undoLastCommit(_ hash: String) async throws -> String {
        let commit = try await undoableCommit()
        guard commit.hash == hash else {
            throw GitError(kind: .cannotUndoCommit(.moved), command: ["reset", "--soft", "HEAD~1"])
        }
        let message = try await git(["log", "-1", "--format=%B", hash]).output.trimmed
        try await git(["reset", "--soft", commit.parents[0]], readOnly: false)
        return message
    }

    /// Deletes a local branch with `git branch -d`, which refuses if its commits aren't merged anywhere else.
    /// The branch on the remote stays.
    ///
    /// - Returns: The short hash it pointed at, for getting it back.
    @discardableResult
    func deleteBranch(_ branch: Branch) async throws -> String {
        let args = ["branch", "--delete", "--", branch.name]
        guard branch.kind == .local else { throw GitError(kind: .branchNotFound, command: args) }
        let tip = try await git(["rev-parse", "--verify", "--quiet", "--short", "refs/heads/\(branch.name)"], allowFailure: true)
        guard tip.succeeded else { throw GitError(kind: .branchNotFound, command: args) }
        try await git(args, readOnly: false)
        return tip.output.trimmed
    }
}

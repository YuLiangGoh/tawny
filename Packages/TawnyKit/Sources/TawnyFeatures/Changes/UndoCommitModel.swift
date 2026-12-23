import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Undo Last Commit…: the way to fix a commit's message or add a forgotten file before pushing it.
public extension PopoverModel {
    /// Whether the menu offers it. Git has the last word: `undoableCommit` also checks for merges, the
    /// first commit, and commits pushed under another branch name.
    func canUndoCommit(_ item: RepoItem) -> Bool {
        guard canStart(item), let status = item.snapshot.status, status.operationInProgress == nil else { return false }
        return status.branch.ahead > 0 || status.branch.canPublish
    }

    /// After confirming, takes the last commit back. Its changes are uncommitted again and its message
    /// returns to the commit field, above anything already typed there.
    func undoLastCommit(_ id: UUID) {
        guard let before = item(id), canUndoCommit(before) else { return }
        undoErrors[id] = nil
        Task {
            guard let store, let host else { return }
            do throws(GitError) {
                let commit = try await store.undoableCommit(id)
                guard await host.confirmUndoCommit(subject: commit.subject),
                      let item = item(id), canStart(item) else { return }
                pending[id] = PendingAction(.undoCommit)
                defer { pending[id] = nil }
                let message = try await store.undoLastCommit(id, hash: commit.hash)
                let typed = draft(id).message.trimmingCharacters(in: .whitespacesAndNewlines)
                setMessage(typed.isEmpty ? message : "\(message)\n\n\(typed)", for: id)
                closeCommit()
                setTab(.changes, for: id)
                failures[id] = nil
                showFooter("Undid “\(commit.subject)”. Its changes are uncommitted again.", isSuccess: true)
            } catch {
                guard error.kind != .cancelled else { return }
                undoErrors[id] = error
            }
        }
    }

    func dismissUndoError(_ id: UUID) {
        undoErrors[id] = nil
    }
}

/// Why the last commit couldn't be undone, under the branch header.
struct UndoFailureBanner: View {
    let model: PopoverModel
    let id: UUID
    let error: GitError

    var body: some View {
        InlineFeedback(
            .error,
            title: ErrorCopy.title(error, action: .undoCommit, remote: nil),
            message: ErrorCopy.message(error, action: .undoCommit),
            details: error.technicalDetails
        ) {
            TawnyButton("Dismiss", kind: .plain, size: .small) { model.dismissUndoError(id) }
        }
        .accessibilityIdentifier("undo-error")
    }
}

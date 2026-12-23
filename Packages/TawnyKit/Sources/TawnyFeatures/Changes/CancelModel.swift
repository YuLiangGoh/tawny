import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Cancelling a fetch, pull, push or commit that takes too long.
public extension PopoverModel {
    /// The action Cancel would stop, if any.
    func cancellableAction(_ item: RepoItem) -> RepoAction? {
        if let action = item.snapshot.busyAction {
            return action.canCancel ? action : nil
        }
        // Between the two halves of Commit & Push.
        return pending[item.id] == .commitAndPush ? .push : nil
    }

    func isCancelling(_ item: RepoItem) -> Bool {
        item.snapshot.isCancelling || cancelledPushes.contains(item.id)
    }

    /// Commit & Push is one action to the user, so cancelling its commit also stops the push from starting.
    func cancel(_ id: UUID) {
        guard let item = item(id), cancellableAction(item) != nil, !isCancelling(item) else { return }
        if pending[id] == .commitAndPush {
            cancelledPushes.insert(id)
        }
        store?.cancel(id)
    }
}

extension OverviewPresentation {
    /// The footer once an action was cancelled: what state things are in now.
    static func cancelledMessage(_ action: RepoAction) -> String {
        switch action {
        case .fetch: "Cancelled the fetch."
        case .pull: "Cancelled the pull. Your files weren’t changed."
        // The remote may have taken the commits just before the connection closed.
        case .push: "Cancelled the push. Fetch to see if it got through."
        case .commit: "Cancelled the commit. Your message is still here."
        default: "Cancelled."
        }
    }

    static func cancelTitle(_ action: RepoAction) -> String {
        switch action {
        case .fetch: "Cancel Fetch"
        case .pull: "Cancel Pull"
        case .push: "Cancel Push"
        case .commit: "Cancel Commit"
        default: "Cancel"
        }
    }
}

/// Takes the More menu's place while an action you started runs, so nothing else moves.
struct CancelButton: View {
    let model: PopoverModel
    let item: RepoItem
    let action: RepoAction

    var body: some View {
        let isCancelling = model.isCancelling(item)
        let title = isCancelling ? "Cancelling…" : OverviewPresentation.cancelTitle(action)
        Button { model.cancel(item.id) } label: {
            Image(systemName: "xmark.circle")
                .font(.system(size: 13))
                .frame(width: 24, height: TawnySize.controlHeight)
        }
        .buttonStyle(TawnyButtonStyle(.icon))
        .disabled(isCancelling)
        .keyboardShortcut(".", modifiers: .command)
        .help(isCancelling ? title : "\(title) (⌘.)")
        .accessibilityLabel(title)
        .accessibilityIdentifier("cancel-action")
    }
}

import AppKit
import TawnyCore
import TawnyFeatures

extension AppDelegate {
    // MARK: - Notifications (Phase 17)

    /// After a background fetch: tell the user about new commits on remotes, if the policy says so.
    func backgroundFetched(_ results: [FetchedBehind]) {
        // Pull request status rides on the auto-fetch round (Phase 20), at most once a minute each.
        if let pullRequests = popoverModel?.pullRequests {
            Task { await pullRequests.refresh(results.map(\.id)) }
        }
        let popoverIsOpen = panelHost?.isOpen ?? false
        let rising = results.filter { $0.after > $0.before }.map(\.name)
        UserNotifier.log.debug("""
        Background fetch: \(results.count) repositories, more incoming in \(rising, privacy: .public); \
        setting \(self.settings.notifiesAboutNewCommits), popover open \(popoverIsOpen)
        """)
        guard let notification = NotificationPolicy.notification(
            for: results,
            isEnabled: settings.notifiesAboutNewCommits,
            popoverIsOpen: popoverIsOpen
        ) else { return }
        Task { await notifier.post(notification) }
    }

    /// A pull request's checks started failing. Not while the popover is open: its badge shows it.
    func checksFailed(_ failed: FailedChecks) {
        guard settings.notifiesAboutFailedChecks, panelHost?.isOpen != true,
              let name = popoverModel?.items.first(where: { $0.id == failed.repositoryID })?.repository.displayName
        else { return }
        Task { await notifier.post(failed, repository: name) }
    }

    /// A click on a notification: the popover, at the repository's incoming commits.
    func show(_ click: UserNotifier.Click) {
        if case let .web(url) = click {
            NSWorkspace.shared.open(url)
            return
        }
        guard let model = popoverModel, let panelHost else { return }
        switch click {
        case .web:
            return
        case let .repository(id):
            guard model.items.contains(where: { $0.id == id }) else {
                pendingClick = click // still loading; shown once the list is there
                panelHost.open()
                return
            }
            model.showIncoming(id)
        case .repositoriesToPull:
            model.showRepositoriesToPull()
        }
        settingsWindow?.close()
        panelHost.open()
    }

    func showPendingClick() {
        guard let click = pendingClick else { return }
        pendingClick = nil
        show(click)
    }
}

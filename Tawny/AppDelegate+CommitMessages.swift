import Foundation
import TawnyCore
import TawnyFeatures

extension AppDelegate {
    // MARK: - Commit message suggestions (Phase 23)

    /// Who writes suggestions, from Settings → Commit Messages. Demo runs never use Apple's model,
    /// the Keychain or the network; `-TawnyDemoCommitMessages ready|slow|failing` answers from fixtures.
    func makeCommitMessages() -> CommitMessageService {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "TawnyDemo") != nil {
                let mode = UserDefaults.standard.string(forKey: "TawnyDemoCommitMessages")
                    .flatMap(DemoCommitMessages.Mode.init(rawValue:))
                return DemoCommitMessages.service(mode: mode, chosen: settings.commitMessageProvider)
            }
        #endif
        return CommitMessageService(kind: settings.effectiveCommitMessageProvider())
    }

    /// Settings → Commit Messages changed: the next suggestion uses the new provider.
    func commitMessagesChanged() {
        guard let service = popoverModel?.commitMessages else { return }
        #if DEBUG
            if UserDefaults.standard.string(forKey: "TawnyDemo") != nil {
                service.kind = settings.commitMessageProvider ?? service.kind
                return
            }
        #endif
        service.kind = settings.effectiveCommitMessageProvider()
    }
}

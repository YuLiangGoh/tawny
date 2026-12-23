import AppKit
import SwiftUI
import TawnyCore
import TawnyDesign

/// Settings → General (spec 9.1): launch at login, the menu bar item, the shortcut, the editor,
/// notifications, and the version with its update check.
struct GeneralPane: View {
    let model: PopoverModel
    @Bindable var settings: AppSettings
    let loginItem: LoginItem
    let updates: UpdateChecker
    let notifications: NotificationPermissions
    @State private var loginStatus: LoginItemStatus = .disabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open Tawny when you log in", isOn: Binding(get: { loginStatus != .disabled }, set: { setLogin($0) }))
                    .accessibilityIdentifier("launch-at-login")
                if loginStatus == .requiresApproval {
                    HStack {
                        Text("macOS is waiting for you to allow Tawny in Login Items.")
                            .foregroundStyle(TawnyColor.textSecondary)
                        Spacer()
                        Button("Open Login Items…") { loginItem.openSystemSettings() }
                    }
                }
                if let loginError {
                    Text(loginError)
                        .foregroundStyle(TawnyColor.danger)
                        .accessibilityIdentifier("launch-at-login-error")
                }
            }
            Section("Menu bar") {
                Picker("Show", selection: $settings.showsChangeCount) {
                    Text("Owl and changed-file count").tag(true)
                    Text("Owl only").tag(false)
                }
                .pickerStyle(.radioGroup)
                .accessibilityIdentifier("menu-bar-mode")
            }
            Section {
                LabeledContent("Show or hide Tawny") {
                    HotKeyRecorder(settings: settings)
                }
                if let problem = settings.hotKeyProblem {
                    Text(problem)
                        .foregroundStyle(TawnyColor.danger)
                        .accessibilityIdentifier("hotkey-problem")
                }
            } header: {
                Text("Keyboard shortcut")
            } footer: {
                Text("Works from any app.")
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            Section("Open in") {
                EditorPicker(model: model, settings: settings)
            }
            NotificationsSection(settings: settings, permissions: notifications)
            UpdatesSection(settings: settings, updates: updates)
        }
        .formStyle(.grouped)
        .onAppear { loginStatus = loginItem.status }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            try loginItem.setEnabled(enabled)
            loginError = nil
        } catch {
            loginError = enabled
                ? "macOS didn’t add Tawny to Login Items: \(error.localizedDescription)"
                : "macOS didn’t remove Tawny from Login Items: \(error.localizedDescription)"
        }
        loginStatus = loginItem.status
    }
}

/// New commits on remotes (Phase 17) and failed checks, both off by default. Turning one on asks macOS for
/// permission; if macOS says no, it turns back off and says where to allow it.
struct NotificationsSection: View {
    @Bindable var settings: AppSettings
    let permissions: NotificationPermissions
    @State private var isBlocked = false

    var body: some View {
        Section {
            Toggle(
                "Notify about new commits on remotes",
                isOn: Binding(get: { settings.notifiesAboutNewCommits }, set: { set($0) })
            )
            .accessibilityIdentifier("notify-new-commits")
            Toggle(
                "Notify when a pull request’s checks fail",
                isOn: Binding(get: { settings.notifiesAboutFailedChecks }, set: { setFailedChecks($0) })
            )
            .disabled(!hasAccount && !settings.notifiesAboutFailedChecks)
            .accessibilityIdentifier("notify-failed-checks")
            if isBlocked {
                HStack(alignment: .firstTextBaseline) {
                    Text("Notifications for Tawny are off in macOS. Allow them in System Settings, then turn this on.")
                        .foregroundStyle(TawnyColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("notifications-blocked")
                    Spacer()
                    Button("Open Notification Settings…") { permissions.openSystemSettings() }
                        .accessibilityIdentifier("open-notification-settings")
                }
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("""
            New commits are ones a background fetch finds that you haven’t pulled; a group can turn this on or \
            off for its repositories in Repositories. Checks are for each repository’s current branch\
            \(hasAccount ? "" : ", and need an account in Accounts"). Neither shows while Tawny is open.
            """)
            .foregroundStyle(TawnyColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .task { await check() }
    }

    private var hasAccount: Bool {
        settings.forgeAccounts.contains(where: \.isEnabled)
    }

    private func setFailedChecks(_ isOn: Bool) {
        Task { isBlocked = await settings.setNotifiesAboutFailedChecks(isOn, permissions: permissions) }
    }

    private func set(_ isOn: Bool) {
        Task { isBlocked = await settings.setNotifiesAboutNewCommits(isOn, permissions: permissions) }
    }

    private func check() async {
        isBlocked = await settings.notificationsBlocked(permissions: permissions)
    }
}

/// The version, and whether a newer one has been released (GitHub Releases). Updates are
/// installed by hand.
struct UpdatesSection: View {
    @Bindable var settings: AppSettings
    let updates: UpdateChecker

    var body: some View {
        Section {
            LabeledContent("Version") {
                Text(updates.currentVersion)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("app-version")
            }
            Toggle("Check for updates automatically", isOn: $settings.checksForUpdates)
                .accessibilityIdentifier("check-for-updates")
            HStack {
                status
                    .accessibilityIdentifier("update-status")
                Spacer()
                if let release = updates.availableUpdate {
                    Button("Download") { NSWorkspace.shared.open(release.url) }
                        .accessibilityIdentifier("download-update")
                }
                Button("Check Now") { Task { await updates.check() } }
                    .disabled(updates.status == .checking)
                    .accessibilityIdentifier("check-now")
            }
        } header: {
            Text("Updates")
        } footer: {
            Text("To update, download the new version and replace Tawny in your Applications folder.")
                .foregroundStyle(TawnyColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var status: some View {
        switch updates.status {
        case .checking:
            Text("Checking…").foregroundStyle(TawnyColor.textSecondary)
        case .upToDate:
            Text("Tawny is up to date.").foregroundStyle(TawnyColor.textSecondary)
        case let .available(release):
            Text("Tawny \(AppVersion(release.version)?.description ?? release.version) is available.")
                .foregroundStyle(TawnyColor.textPrimary)
        case .failed:
            Text("Couldn’t reach GitHub. Check your connection, then try again.")
                .foregroundStyle(TawnyColor.warning)
                .fixedSize(horizontal: false, vertical: true)
        case .idle:
            if let lastChecked = updates.lastChecked {
                Text("Last checked \(lastChecked.formatted(.relative(presentation: .named)))")
                    .foregroundStyle(TawnyColor.textSecondary)
            } else {
                Text("Not checked yet").foregroundStyle(TawnyColor.textSecondary)
            }
        }
    }
}

/// The editor used by Open in… and for opening files.
private struct EditorPicker: View {
    let model: PopoverModel
    @Bindable var settings: AppSettings

    var body: some View {
        let installed = model.launcher.installedEditors
        if let first = installed.first {
            Picker("Editor", selection: Binding(
                // A chosen editor that's since been uninstalled shows as Automatic.
                get: { installed.contains { $0.bundleIdentifier == settings.editorID } ? settings.editorID : nil },
                set: { settings.editorID = $0 }
            )) {
                Text("Automatic (\(first.name))").tag(String?.none)
                Divider()
                ForEach(installed) { editor in
                    Text(editor.name).tag(String?.some(editor.bundleIdentifier))
                }
            }
            .accessibilityIdentifier("editor-picker")
        } else {
            LabeledContent("Editor") {
                Text("None found")
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            Text("Install VS Code, Cursor, Zed, Sublime Text or Xcode to open repositories and files from Tawny.")
                .foregroundStyle(TawnyColor.textSecondary)
        }
    }
}

/// Settings → Appearance (spec 4.1, 9.2). Applies at once, everywhere but the menu bar owl.
struct AppearancePane: View {
    @Bindable var settings: AppSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(AppearanceMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("appearance-picker")
            } footer: {
                Text(footer)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                LabeledContent("Transparency") {
                    Slider(value: $settings.transparency, in: 0 ... 1) {
                        Text("Transparency")
                    } minimumValueLabel: {
                        Text("Solid")
                    } maximumValueLabel: {
                        Text("Clear")
                    }
                    .labelsHidden()
                    .accessibilityValue(transparencyDescription)
                    .accessibilityIdentifier("transparency-slider")
                }
                if settings.transparency != AppSettings.defaultTransparency {
                    HStack {
                        Spacer()
                        Button("Use Default") { settings.transparency = AppSettings.defaultTransparency }
                            .accessibilityIdentifier("transparency-default")
                    }
                }
            } footer: {
                Text(transparencyFooter)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
    }

    private var transparencyDescription: String {
        switch settings.transparency {
        case 0: "Solid"
        case AppSettings.defaultTransparency: "Default"
        case 1: "Clearest"
        default: "\(Int((settings.transparency * 100).rounded())) percent"
        }
    }

    private var transparencyFooter: String {
        if reduceTransparency {
            return "Reduce Transparency is on in macOS, so the popover stays solid."
        }
        return "How much of the desktop shows through the popover. "
            + "Clearer settings can make text harder to read over a busy wallpaper."
    }

    private var footer: String {
        let mode = switch settings.appearance {
        case .system: "System follows the appearance set in macOS, and switches when macOS does."
        case .light: "Tawny stays light, even when macOS is dark."
        case .dark: "Tawny stays dark, even when macOS is light."
        }
        return mode + " The owl in the menu bar always matches the menu bar."
    }
}

import Foundation

/// The `PATH` your login shell sets up, for the programs Git starts.
///
/// macOS starts apps with a bare `PATH` (`/usr/bin:/bin:/usr/sbin:/sbin`). Git itself is found by
/// `GitLocator`, but Git also runs hooks, `git-lfs`, `gpg` and credential helpers, and those are looked
/// up in `PATH`. So Tawny asks the shell once per launch, the way editors do.
public final class ShellPath: @unchecked Sendable {
    // @unchecked: `resolved` is guarded by `lock`.
    private let lock = NSLock()
    private var resolved: String?
    private var reading: Task<Void, Never>?

    /// Where Homebrew and other installers put programs. Used while the shell hasn't answered, or if it can't.
    static let fallbackFolders = ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin"]
    private static let marker = "__TAWNY_PATH__"

    /// Starts asking `shell` straight away.
    ///
    /// - Parameter timeout: A shell that takes longer (waiting for input, say) is stopped, and the
    ///   fallback folders are used.
    public init(
        shell: URL = ShellPath.loginShell,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        timeout: Duration = .seconds(10)
    ) {
        reading = Task.detached { [weak self] in
            let path = await Self.read(shell: shell, environment: environment, timeout: timeout)
            self?.finish(path)
        }
    }

    /// Waits for the shell's answer (or its timeout).
    func wait() async {
        await reading?.value
    }

    /// `base` with the shell's folders first, then the fallback folders it lacks.
    func merged(with base: String?) -> String {
        let shell = lock.withLock { resolved }
        var seen = Set<String>()
        let folders = [shell, base].compactMap(\.self).flatMap { $0.split(separator: ":").map(String.init) }
        return (folders + Self.fallbackFolders)
            .filter { seen.insert($0).inserted }
            .joined(separator: ":")
    }

    private func finish(_ path: String?) {
        lock.withLock { resolved = path }
    }

    /// Runs the shell as an interactive login shell, because version managers such as nvm are often set
    /// up in `.zshrc`, which only interactive shells read. The markers skip anything those files print.
    private static func read(shell: URL, environment: [String: String], timeout: Duration) async -> String? {
        let script = "echo \(marker); /usr/bin/printenv PATH; echo \(marker)"
        let result = try? await GitRunner(executableURL: shell, baseEnvironment: environment).run(
            ["-ilc", script],
            in: FileManager.default.homeDirectoryForCurrentUser,
            timeout: timeout
        )
        return result.flatMap { parse($0.output) }
    }

    static func parse(_ output: String) -> String? {
        let parts = output.components(separatedBy: marker)
        guard parts.count >= 3 else { return nil }
        let path = parts[parts.count - 2].trimmed
        return path.isEmpty ? nil : path
    }

    /// The account's shell. `SHELL` isn't always set for apps, so ask the user database.
    public static var loginShell: URL {
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if FileManager.default.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return URL(fileURLWithPath: "/bin/zsh")
    }
}

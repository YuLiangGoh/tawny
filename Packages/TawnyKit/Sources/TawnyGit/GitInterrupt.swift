import Darwin
import Foundation

/// Lets the user cancel an action part-way (the Cancel button).
///
/// An action marks the steps that are safe to stop, by passing this to them. A request made during any
/// other step waits for the next safe one, and does nothing if there isn't one: the action then finishes.
public final class GitInterrupt: @unchecked Sendable {
    // @unchecked: `requested` and `stop` are guarded by `lock`.
    private let lock = NSLock()
    private var requested = false
    private var stop: (@Sendable () -> Void)?

    public init() {}

    public func request() {
        let stop = lock.withLock {
            requested = true
            return self.stop
        }
        stop?()
    }

    /// Starts a step that `stop` can end. Throws if the user has already cancelled.
    func begin(_ stop: @escaping @Sendable () -> Void) throws {
        try lock.withLock {
            guard !requested else { throw GitRunnerError.cancelled }
            self.stop = stop
        }
    }

    func end() {
        lock.withLock { stop = nil }
    }
}

enum GitStopScope: Sendable {
    case everything
    /// Only a `git <name>` that this command started itself.
    case child(String)
}

public extension GitRunner {
    /// What cancelling one `git` command stops.
    struct Stop: Sendable {
        let interrupt: GitInterrupt
        let scope: GitStopScope

        static func everything(_ interrupt: GitInterrupt?) -> Stop? {
            interrupt.map { Stop(interrupt: $0, scope: .everything) }
        }

        static func child(_ name: String, _ interrupt: GitInterrupt?) -> Stop? {
            interrupt.map { Stop(interrupt: $0, scope: .child(name)) }
        }
    }
}

/// Finding out what a child process runs.
enum ProcessArguments {
    /// The second argument of a process, e.g. `fetch` for `git fetch --update-head-ok`.
    static func subcommand(of pid: pid_t) -> String? {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        return parse(Array(buffer.prefix(size)))
    }

    /// The layout is: argument count, the program's path, zero padding, then each argument ending in a zero.
    static func parse(_ buffer: [UInt8]) -> String? {
        let header = MemoryLayout<Int32>.size
        guard buffer.count > header else { return nil }
        let count = buffer.prefix(header).withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard count >= 2 else { return nil }
        let arguments = buffer.dropFirst(header).drop { $0 != 0 }.drop { $0 == 0 }
        let parts = arguments.split(separator: 0, maxSplits: 2, omittingEmptySubsequences: false)
        return parts.count >= 2 ? String(decoding: parts[1], as: UTF8.self) : nil
    }
}

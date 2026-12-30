/// A program started to play something, in a window of its own. Stopping the terminal's command with Ctrl-C does not reach it: whoever
/// started it stops it.
public protocol PlayerProcess: AnyObject, Sendable {
    /// The system's number for it.
    var processId: Int32 { get }
    var hasEnded: Bool { get }
    /// Waits until it has ended; its exit code (128 and the signal's number when a signal ended it).
    func ended() async -> Int32
    /// Asks it to end, and makes it if it hasn't within a moment. Returns at once.
    func stop()
}

/// Starts players.
public protocol PlayerProcesses: Sendable {
    /// `program`: the whole path. Nothing it prints reaches the terminal. Throws when it can't be started.
    func start(program: String, arguments: [String]) throws -> any PlayerProcess
}

public struct PlayerNotStarted: Error, Equatable {
    public var program: String

    public init(program: String) { self.program = program }
}

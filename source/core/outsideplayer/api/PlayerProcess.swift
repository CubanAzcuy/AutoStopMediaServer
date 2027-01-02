/// A program started to play something. Stopping the terminal's command with Ctrl-C does not reach
/// it: whoever started it stops it.
public protocol PlayerProcess: AnyObject, Sendable {
    /// The system's number for it.
    var processId: Int32 { get }
    var hasEnded: Bool { get }
    /// Waits until it has ended; its exit code (128 and the signal's number when a signal ended
    /// it).
    func ended() async -> Int32
    /// Asks it to end, and makes it if it hasn't within a moment. Returns at once.
    func stop()
}

/// Where a started player shows what it plays.
public enum PlayerPicture: Sendable, Equatable {
    /// A window of its own. Nothing it prints reaches the terminal.
    case ownWindow
    /// The terminal the command runs in: what the player writes is drawn there, and it hears when
    /// the terminal changes size. It still reads nothing from the terminal: keys stay the
    /// command's.
    case thisTerminal
}

/// What makes a started player end when the command that started it is gone without having stopped
/// it: killed outright, or crashed.
public enum PlayerLifeline: Sendable, Equatable {
    /// Nothing does: such a player plays on with nobody to tell it anything.
    case none
    /// Every started player has the file of this number open, to read. Nothing ever comes from it,
    /// and it is at its end the moment the command is gone, however it went. The player has to be
    /// told to end when that file does.
    case file(Int32)
    /// The system ends the player with the command. The player is told nothing.
    case system
}

/// Starts players.
public protocol PlayerProcesses: Sendable {
    /// What ends the players started here when the command is gone without stopping them.
    var lifeline: PlayerLifeline { get }
    /// `program`: the whole path. Throws when it can't be started.
    func start(program: String, arguments: [String], picture: PlayerPicture) throws
        -> any PlayerProcess
}

extension PlayerProcesses {
    public var lifeline: PlayerLifeline { .none }

    public func start(program: String, arguments: [String]) throws -> any PlayerProcess {
        try start(program: program, arguments: arguments, picture: .ownWindow)
    }
}

public struct PlayerNotStarted: Error, Equatable {
    public var program: String

    public init(program: String) { self.program = program }
}

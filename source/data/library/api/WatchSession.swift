/// Where a session's watching stands: the one thing pages observe from the `WatchClock`.
public enum WatchSession: Equatable, Sendable {
    /// Watching is allowed. `minutesLeft`: a timed account's minutes left; nil: no time limit.
    case active(minutesLeft: Int?)

    /// A timed account's time is over, for `reason`: the "Time's up" popup shows until OK ends the
    /// session.
    case ended(EndReason)

    /// Every account that isn't timed: always this.
    public static let unlimited = WatchSession.active(minutesLeft: nil)
}

/// Why a timed session ended.
public enum EndReason: Equatable, Sendable {
    /// The time picked at sign-in is used up.
    case noTimeLeft

    /// Some time is left, but nothing is short enough to fit in it.
    case nothingFits
}

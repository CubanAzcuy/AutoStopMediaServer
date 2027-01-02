import DataLibraryApi

extension EndReason {
    /// What the "Time's up" popup says, for the pages a timed account browses. Each watches the
    /// `WatchClock` and shows it on `ended`; its OK ends the session with `timeUpEnding` and goes
    /// to Accounts.
    public var timeUpMessage: String {
        switch self {
            case .noTimeLeft: "There's no time left to watch."
            case .nothingFits: "Nothing is short enough to fit in the time left."
        }
    }

    /// Why the session ended, for the Accounts screen.
    public var timeUpEnding: String { "Time's up. \(timeUpMessage)" }
}

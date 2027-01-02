import DataLibraryApi
import SdkApi

// A timed account's lengths and what's said when something doesn't fit or would go back, for both
// title pages.

extension MediaItem {
    /// What's left of this to watch from `from` (nil: the start); nil when its length isn't known.
    func lengthFrom(_ from: Duration?) -> Duration? {
        runtime.map { length in max(length - (from ?? .zero), .zero) }
    }
}

/// Why something `length` long (nil: unknown) can't start with `minutesLeft` to go.
func doesntFitNote(_ length: Duration?, minutesLeft: Int?) -> String {
    guard let length else { return "Length unknown: can't play on a timed account" }
    return "Needs \(length.components.seconds / 60) min, only \(minutesLeft ?? 0) min left"
}

/// Why a title stopped at `resume` can't start at `startMs`: that's earlier, and rewind is off (the
/// player's rule, `TimeGrace.canRewind`). Nil when it can.
func rewindRefusal(_ session: WatchSession, startMs: Int64, resume: Duration?) -> String? {
    guard let resume, startMs < resume.milliseconds, !TimeGrace.canRewind(session) else {
        return nil
    }
    return switch session {
        case .ended: "Rewind is off: time's up"
        case .active:
            """
            Rewind is off: less than \(TimeGrace.rewindBuffer.components.seconds / 60) minutes \
            left
            """
    }
}

extension Duration {
    var milliseconds: Int64 {
        components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000
    }
}

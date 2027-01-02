/// How much over the time left a title may run and still be offered: a 1 h 39 m film with 1 h 30 m
/// left is fine. Grows with the time left, between `points` in a straight line; past the last, each
/// doubling of the time adds the last two graces together (Fibonacci-like: 15, 28, 43…).
public enum TimeGrace {
    /// With this much time left, or less, a timed account can no longer go backwards (see
    /// `canRewind`).
    public static let rewindBuffer: Duration = .seconds(5 * 60)

    /// Time left (minutes) → grace (minutes).
    private static let points: [(at: Double, grace: Double)] = [
        (0, 0),
        (10, 2),
        (15, 3),
        (30, 5),
        (60, 7),
        (90, 9),
        (105, 11),
        (120, 13),
        (180, 15),
    ]

    /// Whether playback may go back to an earlier position. A title that's playing may finish after
    /// the time is up, so rewinding near the end, over and over, would stretch the limit: a timed
    /// account can only rewind while more than `rewindBuffer` is left. Untimed accounts always can.
    public static func canRewind(_ session: WatchSession) -> Bool {
        switch session {
            case .active(let minutesLeft):
                minutesLeft.map { Int64($0) > rewindBuffer.components.seconds / 60 } ?? true
            case .ended: false
        }
    }

    /// The grace for `left`.
    public static func of(_ left: Duration) -> Duration {
        let minutes = Double(left.components.seconds) / 60
        if minutes <= 0 { return .zero }
        let points = pointsUpTo(minutes)
        let upper = points.firstIndex { $0.at >= minutes } ?? points.count - 1
        let from = points[upper - 1]
        let to = points[upper]
        let grace = from.grace + (to.grace - from.grace) * (minutes - from.at) / (to.at - from.at)
        return .seconds(Int64(grace * 60))
    }

    /// `points`, continued past 3 h (doubling the time, Fibonacci the grace) until one is at or
    /// past `minutes`.
    private static func pointsUpTo(_ minutes: Double) -> [(at: Double, grace: Double)] {
        var extended = points
        while extended[extended.count - 1].at < minutes {
            let last = extended[extended.count - 1]
            let before = extended[extended.count - 2].grace
            extended.append((last.at * 2, last.grace + before))
        }
        return extended
    }

    /// Whether something `length` long can start with `left` to go.
    public static func fits(_ length: Duration, _ left: Duration) -> Bool {
        length <= left + of(left)
    }
}
